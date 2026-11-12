---
type: "query"
date: "2026-11-11T10:15:50.436262+00:00"
question: "Bagaimana alur register management dari UI ke binding perangkat?"
contributor: "graphify"
outcome: "useful"
source_nodes: ["RegisterManagementScreen", "RegisterManagementNotifier", "registerManagementProvider", "selectedRegisterProvider", "currentRoleProvider"]
---

# Q: Bagaimana alur register management dari UI ke binding perangkat?

## Answer

RegisterManagementScreen mereferensikan registerManagementProvider, selectedRegisterProvider, dan currentRoleProvider. RegisterManagementNotifier memuat register termasuk nonaktif, menjalankan mutasi lewat RegisterService, lalu menginvalidasi daftar authorized dan selected register agar binding perangkat divalidasi ulang.

## Outcome

- Signal: useful

## Source Nodes

- RegisterManagementScreen
- RegisterManagementNotifier
- registerManagementProvider
- selectedRegisterProvider
- currentRoleProvider