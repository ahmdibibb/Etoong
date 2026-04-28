import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../config/luxury_theme.dart';
import '../models/transaction.dart';

class TransactionTile extends StatelessWidget {
  final Transaction transaction;
  final VoidCallback? onTap;

  const TransactionTile({
    super.key,
    required this.transaction,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final formatCurrency = NumberFormat.currency(locale: 'id_ID', symbol: 'Rp ', decimalDigits: 0);
    final isCash = transaction.paymentMethod.toLowerCase() == 'cash' || transaction.paymentMethod.toLowerCase() == 'tunai';
    final isTransfer = transaction.paymentMethod.toLowerCase() == 'transfer';
    
    // Status colours
    final pillBg = isCash ? const Color(0xFFF0FDF4) : (isTransfer ? const Color(0xFFFAF5FF) : const Color(0xFFEFF6FF));
    final pillText = isCash ? const Color(0xFF166534) : (isTransfer ? const Color(0xFF6B21A8) : const Color(0xFF1E40AF));
    final dotColor = isCash ? const Color(0xFF4ADE80) : (isTransfer ? const Color(0xFFA855F7) : const Color(0xFF3B82F6));
    final statusLabel = isCash ? 'Tunai' : (isTransfer ? 'Transfer' : 'EDC');

    return InkWell(
      onTap: onTap,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                // Dynamic Icon
                Container(
                  width: 44,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.black),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  alignment: Alignment.center,
                  child: isCash ? _buildCashIconInner() : (isTransfer ? _buildTransferIconInner() : _buildEdcIconInner()),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        transaction.invoiceNumber,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827),
                          height: 1.2,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DateFormat('dd MMM yyyy, HH:mm').format(transaction.createdAt.toLocal()),
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatCurrency.format(transaction.totalAmount),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: pillBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: dotColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      statusLabel,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: pillText,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCashIconInner() {
    return Container(
      width: 28,
      height: 14,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(2),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 6,
        height: 6,
        decoration: const BoxDecoration(
          color: Colors.black,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget _buildEdcIconInner() {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 1.5, color: Colors.black, width: double.infinity, margin: const EdgeInsets.only(bottom: 2)),
          Row(
            children: [
              Container(width: 8, height: 1.5, color: Colors.black, margin: const EdgeInsets.only(right: 4)),
              Container(width: 4, height: 1.5, color: Colors.black, margin: const EdgeInsets.only(right: 4)),
              Container(width: 4, height: 1.5, color: Colors.black),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildTransferIconInner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(width: 12, height: 1.5, color: Colors.black),
              const SizedBox(width: 2),
              Container(
                width: 0,
                height: 0,
                decoration: const BoxDecoration(
                  border: Border(
                    left: BorderSide(width: 3, color: Colors.black),
                    top: BorderSide(width: 2, color: Colors.transparent),
                    bottom: BorderSide(width: 2, color: Colors.transparent),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              Container(
                width: 0,
                height: 0,
                decoration: const BoxDecoration(
                  border: Border(
                    right: BorderSide(width: 3, color: Colors.black),
                    top: BorderSide(width: 2, color: Colors.transparent),
                    bottom: BorderSide(width: 2, color: Colors.transparent),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              Container(width: 12, height: 1.5, color: Colors.black),
            ],
          ),
        ],
      ),
    );
  }
}
