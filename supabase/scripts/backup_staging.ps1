# Backup Supabase Etoong Dev (read-only, tanpa Docker)
#
# Latar belakang: `supabase db dump` memerlukan Docker/Podman yang tidak tersedia
# di host ini. Skrip ini memakai dua jalur resmi Supabase CLI yang tidak
# membutuhkan Docker:
#
#   1. `db schema declarative generate` -> DDL schema (tables, functions, RLS,
#      grants, policies, triggers, indexes) untuk schema terpilih.
#   2. `db query --remote --read-only -o csv` -> data per tabel sebagai CSV.
#
# Semua query berjalan dalam transaksi read-only. Tidak ada DDL/DML.
# Jalankan:  powershell -NoProfile -ExecutionPolicy Bypass -File supabase\scripts\backup_staging.ps1
# Opsional:  -ProjectRef <ref> -OutRoot <dir> -Schemas public,auth -RelaclAfter

[CmdletBinding()]
param(
  [string]$ProjectRef = 'yxqfxlcduvbfbfyrpvbg',
  [string]$OutRoot = 'D:\Etoong-db-backups',
  [string[]]$Schemas = @('public', 'auth'),
  [string]$SupabaseExe = "$env:USERPROFILE\scoop\shims\supabase.exe",
  [switch]$RelaclAfter
)

$ErrorActionPreference = 'Continue'

if (-not (Test-Path $SupabaseExe)) {
  throw "Supabase CLI tidak ditemukan di $SupabaseExe"
}

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not (Test-Path (Join-Path $repoRoot 'supabase'))) {
  throw "Skrip harus berada di <repo>/supabase/scripts/"
}

$linkedRefFile = Join-Path $repoRoot 'supabase\.temp\project-ref'
if (Test-Path $linkedRefFile) {
  $linked = (Get-Content -Raw $linkedRefFile).Trim()
  if ($linked -ne $ProjectRef) {
    throw "Project ref tidak cocok. Linked=$linked, diminta=$ProjectRef. STOP."
  }
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$outDir = Join-Path $OutRoot $stamp
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

$log = Join-Path $outDir 'backup.log'
function Write-Log([string]$msg) {
  $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg
  Add-Content -Path $log -Value $line -Encoding UTF8
  Write-Host $line
}

# Jalankan native command: stdout ke file hasil, stderr ke file terpisah.
# Memisahkan keduanya mencegah banner CLI/error PowerShell mengotori CSV.
#
# PENTING: `& cmd 1> file` pada PowerShell 5.1 menulis UTF-16LE (BOM FF FE),
# yang tidak dapat dibaca tool non-Windows. Karena itu stdout ditangkap ke
# variabel lalu ditulis eksplisit sebagai UTF-8 tanpa BOM.
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Write-Utf8NoBom([string]$Path, [string]$Text) {
  [System.IO.File]::WriteAllText($Path, $Text, $Utf8NoBom)
}

function Invoke-Native {
  param([string[]]$ArgList, [string]$CapturePath, [string]$ErrorPath)
  $prev = $ErrorActionPreference
  $ErrorActionPreference = 'Continue'
  try {
    if (-not $ErrorPath) { $ErrorPath = "$CapturePath.stderr" }
    $out = & $SupabaseExe @ArgList 2> $ErrorPath
    $code = $LASTEXITCODE
    $text = (@($out) -join "`n")
    if ($text.Length -gt 0 -and -not $text.EndsWith("`n")) { $text += "`n" }
    Write-Utf8NoBom $CapturePath $text
    # Banner "Target: project ..." selalu ditulis CLI ke stderr. Buang boilerplate
    # PowerShell, lalu simpan hanya bila tersisa penanda kegagalan SQL nyata.
    $noise = 'CategoryInfo|FullyQualifiedErrorId|NativeCommandError|^At .*char:|^\s*\+|^supabase\.exe\s*:|^\s*$'
    $err = @(Get-Content $ErrorPath -ErrorAction SilentlyContinue |
      Where-Object { $_ -notmatch $noise })
    $real = @($err | Where-Object { $_ -match 'ERROR:|FATAL:|^panic:|does not exist|permission denied' })
    if ($real.Count -eq 0) {
      Remove-Item $ErrorPath -Force -ErrorAction SilentlyContinue
    } else {
      $script:NativeErr = $real
      Write-Log "  STDERR: $($real -join ' | ')"
    }
    return $code
  } finally {
    $ErrorActionPreference = $prev
  }
}

Write-Log "Target ref: $ProjectRef"
Write-Log "Output: $outDir"

# ── 1. Schema DDL (declarative export, tanpa Docker) ──
$schemaDir = Join-Path $outDir 'schema'
$workDir = Join-Path $outDir '_workdir'
New-Item -ItemType Directory -Force -Path (Join-Path $workDir 'supabase') | Out-Null
@"
project_id = "etoong-dev"

[db]
port = 54322
shadow_port = 54320
major_version = 17

[db.declarative]
enabled = true
schema_paths = ["schemas"]
"@ | Set-Content -Encoding UTF8 (Join-Path $workDir 'supabase\config.toml')

$schemaArg = ($Schemas -join ',')
Write-Log "Export schema: $schemaArg"
$schemaLog = Join-Path $outDir 'schema_export.log'
$code = Invoke-Native -CapturePath $schemaLog -ArgList @(
  'db','schema','declarative','generate',
  '--workdir', $workDir,
  "--remote=$ProjectRef",
  '--schema', $schemaArg,
  '--output-dir', $schemaDir
)
Get-Content $schemaLog -ErrorAction SilentlyContinue | ForEach-Object { Write-Log "  $_" }
if (-not (Test-Path $schemaDir)) { throw "Export schema gagal: $schemaDir tidak ada" }
$schemaFiles = @(Get-ChildItem $schemaDir -Recurse -File)
Write-Log "Schema files: $($schemaFiles.Count)"
if ($schemaFiles.Count -eq 0) { throw "Export schema kosong" }

# ── 2. Data per tabel (JSONL lossless, read-only) ──
# Catatan: output CSV dari `db query` memakai representasi driver untuk tipe
# jsonb (map[..]) dan tidak selalu valid sebagai input SQL. `to_jsonb(t)::text`
# menghasilkan JSON kanonik yang dapat dipulihkan dengan jsonb_populate_record.
$dataDir = Join-Path $outDir 'data'
New-Item -ItemType Directory -Force -Path $dataDir | Out-Null

$tablesQuery = "select table_name from information_schema.tables where table_schema='public' and table_type='BASE TABLE' order by 1;"
$tablesCsv = Join-Path $outDir '_tables.csv'
Invoke-Native -CapturePath $tablesCsv -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$tablesQuery) | Out-Null

$tableList = @(Get-Content $tablesCsv | Select-Object -Skip 1 | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[a-z0-9_]+$' })
Write-Log "Tabel publik terdeteksi: $($tableList.Count)"

$rowCounts = [ordered]@{}
foreach ($t in $tableList) {
  $file = Join-Path $dataDir "$t.jsonl"
  $sql = "select to_jsonb(t)::text as line from public.$t t;"
  Invoke-Native -CapturePath $file -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$sql) | Out-Null
  # CSV: baris pertama header ("line"), sisanya JSON yang di-quote ganda.
  $dataLines = @(Get-Content $file -ErrorAction SilentlyContinue | Select-Object -Skip 1 | Where-Object { $_.Trim() -ne '' })
  $unquoted = foreach ($l in $dataLines) {
    $v = $l.Trim()
    if ($v.StartsWith('"') -and $v.EndsWith('"')) { $v = $v.Substring(1, $v.Length - 2).Replace('""', '"') }
    $v
  }
  $text = (@($unquoted) -join "`n")
  if ($text.Length -gt 0) { $text += "`n" }
  Write-Utf8NoBom $file $text
  $count = @($unquoted).Count
  $rowCounts[$t] = $count
  Write-Log "  data $t -> $count baris"
}
Remove-Item $tablesCsv -ErrorAction SilentlyContinue

# ── 3. Migration history (tabel mungkin belum ada) ──
$histFile = Join-Path $outDir 'migration_history.csv'
$histProbe = "select (to_regclass('supabase_migrations.schema_migrations') is not null)::text as hist_exists;"
$probeFile = Join-Path $outDir '_hist_probe.csv'
Invoke-Native -CapturePath $probeFile -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$histProbe) | Out-Null
$histExists = ((Get-Content $probeFile -Raw -ErrorAction SilentlyContinue) -match 'true')
if ($histExists) {
  $histSql = "select version, name from supabase_migrations.schema_migrations order by version;"
  Invoke-Native -CapturePath $histFile -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$histSql) | Out-Null
} else {
  Write-Utf8NoBom $histFile "status`nNO_HISTORY_TABLE`n"
}
Remove-Item $probeFile -ErrorAction SilentlyContinue
Write-Log "  migration history -> migration_history.csv (table=$histExists)"

# ── 4. Katalog objek ──
$catalogDir = Join-Path $outDir 'catalog'
New-Item -ItemType Directory -Force -Path $catalogDir | Out-Null

$catalogQueries = [ordered]@{
  functions = "select n.nspname as schema, p.proname as name, pg_get_function_identity_arguments(p.oid) as args, p.prosecdef as security_definer, coalesce(array_to_string(p.proconfig,','),'') as config, pg_get_userbyid(p.proowner) as owner from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' order by 1,2,3;"
  policies = "select schemaname, tablename, policyname, cmd, roles::text, coalesce(qual,'') as using_expr, coalesce(with_check,'') as check_expr from pg_policies where schemaname='public' order by 1,2,3;"
  grants = "select table_schema, table_name, grantee, privilege_type from information_schema.table_privileges where table_schema='public' and grantee in ('anon','authenticated','service_role') order by 1,2,3,4;"
  column_grants = "select table_schema, table_name, column_name, grantee, privilege_type from information_schema.column_privileges where table_schema='public' and grantee in ('anon','authenticated') order by 1,2,3,4;"
  constraints = "select conrelid::regclass::text as table_name, conname, contype, pg_get_constraintdef(oid) as definition from pg_constraint where connamespace='public'::regnamespace order by 1,2;"
  indexes = "select schemaname, tablename, indexname, indexdef from pg_indexes where schemaname='public' order by 1,2,3;"
  triggers = "select c.relname as table_name, t.tgname as trigger_name, case when t.tgtype & 2 = 2 then 'BEFORE' when t.tgtype & 64 = 64 then 'INSTEAD OF' else 'AFTER' end as action_timing, case when t.tgtype & 4 = 4 then 'INSERT' when t.tgtype & 8 = 8 then 'DELETE' when t.tgtype & 16 = 16 then 'UPDATE' else 'OTHER' end as event_manipulation, p.proname as function_name from pg_trigger t join pg_class c on c.oid = t.tgrelid join pg_namespace n on n.oid = c.relnamespace join pg_proc p on p.oid = t.tgfoid where n.nspname = 'public' and not t.tgisinternal order by 1,2;"
  rls_status = "select c.relname as table_name, c.relrowsecurity as rls_enabled, c.relforcerowsecurity as rls_forced from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' order by 1;"
  tables = "select table_name, table_type from information_schema.tables where table_schema='public' order by 1;"
  columns = "select table_name, ordinal_position, column_name, data_type, is_nullable, coalesce(column_default,'') as column_default from information_schema.columns where table_schema='public' order by 1,2;"
  roles = "select rolname, rolcanlogin, rolsuper, rolbypassrls from pg_roles where rolname in ('anon','authenticated','service_role','supabase_read_only_user') order by 1;"
  relacl_before = "select n.nspname as schema, c.relname as object, c.relkind as kind, pg_get_userbyid(c.relowner) as owner, coalesce(array_to_string(c.relacl,';'),'') as acl from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname in ('public','auth') and c.relkind in ('r','v','m','S','p') order by 1,2;"
  row_counts_exact = "select c.relname as table_name, (xpath('/row/c/text()', query_to_xml(format('select count(*) as c from %I.%I', 'public', c.relname), false, true, '')))[1]::text::int as exact_rows from pg_class c join pg_namespace n on n.oid = c.relnamespace where n.nspname = 'public' and c.relkind = 'r' order by 1;"
}

foreach ($key in $catalogQueries.Keys) {
  $file = Join-Path $catalogDir "$key.csv"
  Invoke-Native -CapturePath $file -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$catalogQueries[$key]) | Out-Null
  Write-Log "  catalog $key"
}
# Snapshot ACL sesudah perubahan (opsional). Dipakai bersama relacl_before.csv
# untuk membedakan hak akses sebelum/sesudah migrasi.
if ($RelaclAfter) {
  $file = Join-Path $catalogDir 'relacl_after.csv'
  Invoke-Native -CapturePath $file -ArgList @('db','query',"--remote=$ProjectRef",'--read-only','-o','csv',$catalogQueries['relacl_before']) | Out-Null
  Write-Log '  catalog relacl_after'
}

# ── 4b. Validasi backup: encoding + kecocokan row count + JSON valid ──
# Semua file data harus UTF-8 tanpa BOM dan setiap baris harus JSON valid;
# jumlah baris harus sama dengan count(*) aktual di database.
$exactCounts = @{}
$rcFile = Join-Path $catalogDir 'row_counts_exact.csv'
foreach ($line in (Get-Content $rcFile -ErrorAction SilentlyContinue | Select-Object -Skip 1)) {
  $parts = $line -split ','
  if ($parts.Count -ge 2) { $exactCounts[$parts[0].Trim()] = [int]$parts[1].Trim() }
}

$encodingErrors = @()
$countErrors = @()
$jsonErrors = @()
foreach ($f in (Get-ChildItem $dataDir -File -Filter '*.jsonl')) {
  $bytes = [System.IO.File]::ReadAllBytes($f.FullName)
  if ($bytes.Length -ge 2 -and (($bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) -or ($bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF))) {
    $encodingErrors += "$($f.Name) (UTF-16)"
  }
  if ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) {
    $encodingErrors += "$($f.Name) (BOM)"
  }
  $table = [System.IO.Path]::GetFileNameWithoutExtension($f.Name)
  $rows = @(Get-Content $f.FullName | Where-Object { $_.Trim() -ne '' })
  foreach ($r in $rows) {
    try { $null = $r | ConvertFrom-Json } catch { $jsonErrors += "$table" ; break }
  }
  if ($exactCounts.ContainsKey($table)) {
    if ($rows.Count -ne $exactCounts[$table]) {
      $countErrors += "$table file=$($rows.Count) db=$($exactCounts[$table])"
    }
  }
}
Write-Log "Validasi encoding: $($encodingErrors.Count) masalah"
Write-Log "Validasi row count: $($countErrors.Count) masalah"
Write-Log "Validasi JSON: $($jsonErrors.Count) masalah"
if ($encodingErrors.Count -gt 0) { Write-Log "  ENCODING: $($encodingErrors -join ', ')" }
if ($countErrors.Count -gt 0) { Write-Log "  ROWCOUNT: $($countErrors -join '; ')" }
if ($jsonErrors.Count -gt 0) { Write-Log "  JSON: $($jsonErrors -join ', ')" }

# ── 5. Manifest + checksums ──
$manifest = [ordered]@{
  generated_at_utc = (Get-Date).ToUniversalTime().ToString('o')
  project_ref = $ProjectRef
  project_name = 'Etoong Dev'
  method = 'supabase db schema declarative generate + db query --read-only JSONL'
  docker_required = $false
  schemas = $Schemas
  data_format = 'JSONL (satu objek JSON per baris, hasil to_jsonb(t)::text)'
  limitations = @(
    'auth.users password hash dan token tidak diekspor (hanya metadata schema auth)',
    'storage object files tidak ada saat backup (0 objek, 0 bucket)',
    'realtime/vault/graphql schema tidak diekspor',
    'restore diuji pada PGlite terisolasi (lihat supabase/tests/restore_rehearsal.mjs)'
  )
  row_counts = $rowCounts
  row_counts_exact = $exactCounts
  validation = [ordered]@{
    encoding_errors = $encodingErrors
    row_count_errors = $countErrors
    json_errors = $jsonErrors
  }
  files = @()
}

$allFiles = Get-ChildItem $outDir -Recurse -File |
  Where-Object {
    $_.Name -notin @('manifest.json', 'checksums.sha256', 'backup.log', 'schema_export.log') -and
    $_.FullName -notlike '*\_workdir\*'
  }
foreach ($f in $allFiles) {
  $hash = (Get-FileHash -Path $f.FullName -Algorithm SHA256).Hash
  $rel = $f.FullName.Substring($outDir.Length + 1).Replace('\', '/')
  $manifest.files += [ordered]@{ path = $rel; bytes = $f.Length; sha256 = $hash }
}

$manifestJson = $manifest | ConvertTo-Json -Depth 6
Write-Utf8NoBom (Join-Path $outDir 'manifest.json') $manifestJson

$checksumLines = $manifest.files | ForEach-Object { "$($_.sha256)  $($_.path)" }
Write-Utf8NoBom (Join-Path $outDir 'checksums.sha256') (($checksumLines -join "`n") + "`n")

Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue

Write-Log "Selesai. File: $($manifest.files.Count)"
Write-Log "Manifest: $(Join-Path $outDir 'manifest.json')"
Write-Log "Catatan: _workdir (scratch CLI) dihapus sebelum checksum; tidak masuk manifest."
Write-Host "BACKUP_DIR=$outDir"
