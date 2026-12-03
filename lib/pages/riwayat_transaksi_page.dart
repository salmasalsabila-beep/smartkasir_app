import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helpers/database_helper.dart';
import '../models/transaksi.dart';

class RiwayatTransaksiPage extends StatefulWidget {
  const RiwayatTransaksiPage({super.key});

  @override
  State<RiwayatTransaksiPage> createState() => _RiwayatTransaksiPageState();
}

class _RiwayatTransaksiPageState extends State<RiwayatTransaksiPage> {
  final NumberFormat _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  List<Transaksi> _daftarTransaksi = [];
  Map<String, dynamic> _ringkasanHariIni = {
    'total_omzet': 0.0,
    'jumlah_transaksi': 0,
  };
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _muatRiwayat();
  }

  Future<void> _muatRiwayat() async {
    setState(() => _isLoading = true);
    try {
      final list = await DatabaseHelper.instance.getAllTransaksi();
      final ringkasan = await DatabaseHelper.instance
          .getRingkasanOmzetHariIni();

      if (!mounted) return;
      setState(() {
        _daftarTransaksi = list;
        _ringkasanHariIni = ringkasan;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat riwayat transaksi: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  String _formatTanggal(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return raw;
    return DateFormat('dd/MM/yyyy HH:mm').format(dt);
  }

  Future<void> _bukaDetailTransaksi(Transaksi trx) async {
    final int? idTransaksi = trx.id;
    if (idTransaksi == null) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      final List<DetailTransaksi> details = await DatabaseHelper.instance
          .getDetailTransaksi(idTransaksi);

      if (!mounted) return;
      Navigator.of(context).pop();

      final tanggal = _formatTanggal(trx.tanggalTransaksi);
      final namaKasir = (trx.namaKaryawan?.trim().isNotEmpty ?? false)
          ? trx.namaKaryawan!
          : 'Kasir #${trx.idKaryawan}';
      final namaPelanggan = (trx.namaPelanggan?.trim().isNotEmpty ?? false)
          ? trx.namaPelanggan!
          : 'Pelanggan Umum';

      await showDialog<void>(
        context: context,
        builder: (ctx) {
          return AlertDialog(
            title: Text(trx.nomorFaktur),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Tanggal: $tanggal'),
                  Text('Kasir: $namaKasir'),
                  Text('Pelanggan: $namaPelanggan'),
                  Text('Metode Bayar: ${trx.metodePembayaran}'),
                  Text('Status: ${trx.statusTransaksi}'),
                  const Divider(height: 18),
                  if (details.isEmpty)
                    const Text('Tidak ada rincian item.')
                  else
                    ...details.map(
                      (item) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${item.namaProduk} (${item.jumlahQty}x)',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(_rupiahFormat.format(item.subtotal)),
                          ],
                        ),
                      ),
                    ),
                  const Divider(height: 18),
                  _barisInfo(
                    'Total Belanja',
                    _rupiahFormat.format(trx.totalBelanja),
                    tebal: true,
                  ),
                  _barisInfo('Bayar', _rupiahFormat.format(trx.nominalBayar)),
                  _barisInfo(
                    'Kembalian',
                    _rupiahFormat.format(trx.nominalKembali),
                    tebal: true,
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Tutup'),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memuat detail transaksi: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Widget _barisInfo(String label, String nilai, {bool tebal = false}) {
    final style = TextStyle(
      fontWeight: tebal ? FontWeight.bold : FontWeight.normal,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: style),
          Text(nilai, style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final omzetHariIni = ((_ringkasanHariIni['total_omzet'] as num?) ?? 0)
        .toDouble();
    final jumlahTrxHariIni = ((_ringkasanHariIni['jumlah_transaksi'] ?? _ringkasanHariIni['total_transaksi'] ?? _ringkasanHariIni['count'] ?? 0) as num).toInt();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Transaksi'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _muatRiwayat,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Omzet Hari Ini',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _rupiahFormat.format(omzetHariIni),
                                  style: Theme.of(context).textTheme.titleMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'Transaksi',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$jumlahTrxHariIni trx',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: _daftarTransaksi.isEmpty
                      ? const Center(
                          child: Text('Belum ada transaksi tersimpan.'),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _daftarTransaksi.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final trx = _daftarTransaksi[index];
                            final tanggal = _formatTanggal(
                              trx.tanggalTransaksi,
                            );

                            return ListTile(
                              onTap: () => _bukaDetailTransaksi(trx),
                              leading: const CircleAvatar(
                                child: Icon(Icons.receipt_long),
                              ),
                              title: Text(
                                trx.nomorFaktur,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Text(
                                '$tanggal • ${trx.totalItem} item • ${trx.metodePembayaran}',
                              ),
                              trailing: Text(
                                _rupiahFormat.format(trx.totalBelanja),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
