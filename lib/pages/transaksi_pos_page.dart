import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../helpers/database_helper.dart';
import '../models/karyawan.dart';
import '../models/pelanggan.dart';
import '../models/produk.dart';
import '../models/transaksi.dart';

class _ItemKeranjang {
  final Produk produk;
  int qty;

  _ItemKeranjang({
    required this.produk,
    required this.qty,
  });

  double get hargaEfektif {
    final diskon = produk.diskonPersen;
    if (diskon > 0) {
      return produk.hargaJual * (1 - (diskon / 100));
    }
    return produk.hargaJual;
  }

  double get subtotal => hargaEfektif * qty;
}

class TransaksiPosPage extends StatefulWidget {
  const TransaksiPosPage({super.key});

  @override
  State<TransaksiPosPage> createState() => _TransaksiPosPageState();
}

class _TransaksiPosPageState extends State<TransaksiPosPage> {
  final NumberFormat _rupiahFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp ',
    decimalDigits: 0,
  );

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _bayarController = TextEditingController();

  List<Produk> _semuaProduk = [];
  List<Produk> _produkTersaring = [];
  List<Karyawan> _daftarKaryawan = [];
  List<Pelanggan> _daftarPelanggan = [];
  final List<_ItemKeranjang> _keranjang = [];

  String _kategoriTerpilih = 'Semua';
  Karyawan? _kasirTerpilih;
  Pelanggan? _pelangganTerpilih;
  String _metodePembayaran = 'TUNAI';
  String _nomorFaktur = '';

  bool _isLoading = true;
  bool _isMenyimpan = false;

  @override
  void initState() {
    super.initState();
    _muatDataAwal();
    _searchController.addListener(_filterProduk);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _bayarController.dispose();
    super.dispose();
  }

  Future<void> _muatDataAwal() async {
    setState(() => _isLoading = true);
    try {
      final produkList = await DatabaseHelper.instance.getAllProduk();
      final karyawanList = await DatabaseHelper.instance.getAllKaryawan();
      final pelangganList = await DatabaseHelper.instance.getAllPelanggan();
      final fakturBaru = await DatabaseHelper.instance.generateNomorFaktur();

      if (!mounted) return;
      setState(() {
        _semuaProduk = produkList;
        _daftarKaryawan = karyawanList;
        _daftarPelanggan = pelangganList;
        _nomorFaktur = fakturBaru;

        if (_kasirTerpilih == null && karyawanList.isNotEmpty) {
          _kasirTerpilih = karyawanList.first;
        } else if (_kasirTerpilih != null) {
          final match = karyawanList.where((k) => k.id == _kasirTerpilih!.id);
          if (match.isNotEmpty) {
            _kasirTerpilih = match.first;
          } else if (karyawanList.isNotEmpty) {
            _kasirTerpilih = karyawanList.first;
          }
        }

        if (_pelangganTerpilih != null) {
          final matchPel =
              pelangganList.where((p) => p.id == _pelangganTerpilih!.id);
          _pelangganTerpilih = matchPel.isNotEmpty ? matchPel.first : null;
        }

        _isLoading = false;
      });
      _filterProduk();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _tampilkanPesan('Gagal memuat data POS: $e', isError: true);
    }
  }

  void _filterProduk() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _produkTersaring = _semuaProduk.where((produk) {
        final cocokKategori =
            _kategoriTerpilih == 'Semua' || produk.kategori == _kategoriTerpilih;
        final cocokQuery = query.isEmpty ||
            produk.nama.toLowerCase().contains(query) ||
            produk.kodeProduk.toLowerCase().contains(query);
        return cocokKategori && cocokQuery;
      }).toList();
    });
  }

  List<String> get _daftarKategori {
    final setKategori = <String>{'Semua'};
    for (final p in _semuaProduk) {
      if (p.kategori.trim().isNotEmpty) {
        setKategori.add(p.kategori.trim());
      }
    }
    return setKategori.toList();
  }

  int get _totalItem {
    return _keranjang.fold(0, (sum, item) => sum + item.qty);
  }

  double get _totalBelanja {
    return _keranjang.fold(0.0, (sum, item) => sum + item.subtotal);
  }

  double get _nominalBayar {
    if (_metodePembayaran != 'TUNAI') {
      return _totalBelanja;
    }
    final cleaned = _bayarController.text
        .replaceAll('Rp', '')
        .replaceAll('.', '')
        .replaceAll(',', '')
        .trim();
    return double.tryParse(cleaned) ?? 0.0;
  }

  double get _nominalKembali {
    if (_metodePembayaran != 'TUNAI') return 0.0;
    final selisih = _nominalBayar - _totalBelanja;
    return selisih > 0 ? selisih : 0.0;
  }

  void _tambahKeKeranjang(Produk produk) {
    if (produk.stok <= 0) {
      _tampilkanPesan('Stok "${produk.nama}" habis.', isError: true);
      return;
    }

    setState(() {
      final index = _keranjang.indexWhere((item) => item.produk.id == produk.id);
      if (index >= 0) {
        final currentQty = _keranjang[index].qty;
        if (currentQty >= produk.stok) {
          _tampilkanPesan(
            'Qty maksimal untuk "${produk.nama}" adalah ${produk.stok}.',
            isError: true,
          );
          return;
        }
        _keranjang[index].qty += 1;
      } else {
        _keranjang.add(_ItemKeranjang(produk: produk, qty: 1));
      }

      if (_metodePembayaran == 'TUNAI' && _bayarController.text.isEmpty) {
        _bayarController.text = _totalBelanja.toInt().toString();
      }
    });
  }

  void _ubahQtyKeranjang(int index, int delta) {
    if (index < 0 || index >= _keranjang.length) return;
    final item = _keranjang[index];
    final nextQty = item.qty + delta;

    setState(() {
      if (nextQty <= 0) {
        _keranjang.removeAt(index);
      } else if (nextQty > item.produk.stok) {
        _tampilkanPesan(
          'Stok tersedia hanya ${item.produk.stok} unit.',
          isError: true,
        );
      } else {
        item.qty = nextQty;
      }
    });
  }

  void _bersihkanKeranjang() {
    setState(() {
      _keranjang.clear();
      _bayarController.clear();
    });
  }

  void _tampilkanPesan(String pesan, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade700,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _prosesSimpanTransaksi() async {
    if (_isMenyimpan) return;

    if (_keranjang.isEmpty) {
      _tampilkanPesan('Keranjang masih kosong.', isError: true);
      return;
    }

    if (_kasirTerpilih == null || _kasirTerpilih!.id == null) {
      _tampilkanPesan('Pilih kasir terlebih dahulu.', isError: true);
      return;
    }

    final totalBelanja = _totalBelanja;
    final nominalBayar = _nominalBayar;

    if (_metodePembayaran == 'TUNAI' && nominalBayar < totalBelanja) {
      _tampilkanPesan(
        'Nominal bayar kurang dari total belanja (${_rupiahFormat.format(totalBelanja)}).',
        isError: true,
      );
      return;
    }

    setState(() => _isMenyimpan = true);

    try {
      final fakturFinal = _nomorFaktur.isNotEmpty
          ? _nomorFaktur
          : await DatabaseHelper.instance.generateNomorFaktur();
      final sekarangIso = DateTime.now().toIso8601String();
      final kembali = _nominalKembali;

      final transaksiBaru = Transaksi(
        nomorFaktur: fakturFinal,
        tanggalTransaksi: sekarangIso,
        idKaryawan: _kasirTerpilih!.id!,
        idPelanggan: _pelangganTerpilih?.id,
        totalItem: _totalItem,
        totalBelanja: totalBelanja,
        nominalBayar: nominalBayar,
        nominalKembali: kembali,
        metodePembayaran: _metodePembayaran,
        statusTransaksi: 'SELESAI',
      );

      final details = <DetailTransaksi>[];
      for (final item in _keranjang) {
        if (item.produk.id == null) continue;
        details.add(
          DetailTransaksi(
            idTransaksi: 0,
            idProduk: item.produk.id!,
            namaProduk: item.produk.nama,
            hargaSatuan: item.hargaEfektif,
            jumlahQty: item.qty,
            subtotal: item.subtotal,
          ),
        );
      }

      final idBaru = await DatabaseHelper.instance.simpanTransaksi(
        transaksiBaru,
        details,
      );

      if (!mounted) return;
      setState(() => _isMenyimpan = false);

      await _tampilkanDialogStruk(
        idTransaksi: idBaru,
        transaksi: transaksiBaru,
        details: details,
        namaKasir: _kasirTerpilih!.namaKaryawan,
        namaPelanggan: _pelangganTerpilih?.namaPelanggan ?? 'Pelanggan Umum',
      );

      _bersihkanKeranjang();
      await _muatDataAwal();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isMenyimpan = false);
      _tampilkanPesan('Gagal menyimpan transaksi: $e', isError: true);
    }
  }

  Future<void> _tampilkanDialogStruk({
    required int idTransaksi,
    required Transaksi transaksi,
    required List<DetailTransaksi> details,
    required String namaKasir,
    required String namaPelanggan,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.check_circle, color: Colors.green),
              SizedBox(width: 8),
              Text('Transaksi Berhasil'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ID Transaksi: #$idTransaksi'),
                Text('No. Faktur: ${transaksi.nomorFaktur}'),
                Text('Kasir: $namaKasir'),
                Text('Pelanggan: $namaPelanggan'),
                Text('Metode: ${transaksi.metodePembayaran}'),
                const Divider(height: 20),
                ...details.map(
                  (d) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${d.namaProduk} (${d.jumlahQty}x)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_rupiahFormat.format(d.subtotal)),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 20),
                _rowRingkasan('Total Item', '${transaksi.totalItem} pcs'),
                _rowRingkasan(
                  'Total Belanja',
                  _rupiahFormat.format(transaksi.totalBelanja),
                  isBold: true,
                ),
                _rowRingkasan(
                  'Bayar',
                  _rupiahFormat.format(transaksi.nominalBayar),
                ),
                _rowRingkasan(
                  'Kembalian',
                  _rupiahFormat.format(transaksi.nominalKembali),
                  isBold: true,
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Selesai'),
            ),
          ],
        );
      },
    );
  }

  Widget _rowRingkasan(String label, String nilai, {bool isBold = false}) {
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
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
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Kasir POS'),
            if (_nomorFaktur.isNotEmpty)
              Text(
                _nomorFaktur,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh Data',
            onPressed: _isLoading ? null : _muatDataAwal,
            icon: const Icon(Icons.refresh),
          ),
          if (_keranjang.isNotEmpty)
            IconButton(
              tooltip: 'Kosongkan Keranjang',
              onPressed: _bersihkanKeranjang,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 820;
                if (isWide) {
                  return Row(
                    children: [
                      Expanded(flex: 6, child: _bangunPanelProduk()),
                      const VerticalDivider(width: 1),
                      Expanded(flex: 4, child: _bangunPanelCheckout()),
                    ],
                  );
                }
                return Column(
                  children: [
                    Expanded(flex: 5, child: _bangunPanelProduk()),
                    const Divider(height: 1),
                    Expanded(flex: 5, child: _bangunPanelCheckout()),
                  ],
                );
              },
            ),
    );
  }

  Widget _bangunPanelProduk() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: 'Cari nama atau kode produk...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isNotEmpty
                  ? IconButton(
                      onPressed: () => _searchController.clear(),
                      icon: const Icon(Icons.clear),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
              isDense: true,
            ),
          ),
        ),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: _daftarKategori.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final kategori = _daftarKategori[index];
              final terpilih = kategori == _kategoriTerpilih;
              return ChoiceChip(
                label: Text(kategori),
                selected: terpilih,
                onSelected: (_) {
                  setState(() => _kategoriTerpilih = kategori);
                  _filterProduk();
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _produkTersaring.isEmpty
              ? const Center(child: Text('Produk tidak ditemukan.'))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 210,
                    childAspectRatio: 0.85,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemCount: _produkTersaring.length,
                  itemBuilder: (context, index) {
                    final produk = _produkTersaring[index];
                    final stokHabis = produk.stok <= 0;
                    final hargaDiskon = produk.diskonPersen > 0
                        ? produk.hargaJual * (1 - (produk.diskonPersen / 100))
                        : produk.hargaJual;

                    return Card(
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: stokHabis ? null : () => _tambahKeKeranjang(produk),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Flexible(
                                    child: Text(
                                      produk.kategori,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  Text(
                                    'Stok: ${produk.stok}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: stokHabis
                                          ? Colors.red
                                          : Colors.teal.shade700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Expanded(
                                child: Text(
                                  produk.nama,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (produk.diskonPersen > 0)
                                Text(
                                  'Diskon ${produk.diskonPersen}%',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.orange.shade800,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              Text(
                                _rupiahFormat.format(hargaDiskon),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _bangunPanelCheckout() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Karyawan>(
                  value: _kasirTerpilih,
                  decoration: const InputDecoration(
                    labelText: 'Kasir',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _daftarKaryawan
                      .map(
                        (k) => DropdownMenuItem<Karyawan>(
                          value: k,
                          child: Text(
                            k.namaKaryawan,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (val) => setState(() => _kasirTerpilih = val),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<Pelanggan?>(
                  value: _pelangganTerpilih,
                  decoration: const InputDecoration(
                    labelText: 'Pelanggan',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<Pelanggan?>(
                      value: null,
                      child: Text('Umum'),
                    ),
                    ..._daftarPelanggan.map(
                      (p) => DropdownMenuItem<Pelanggan?>(
                        value: p,
                        child: Text(
                          p.namaPelanggan,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (val) => setState(() => _pelangganTerpilih = val),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _keranjang.isEmpty
              ? const Center(
                  child: Text('Tap produk untuk memasukkan ke keranjang.'),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  itemCount: _keranjang.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = _keranjang[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item.produk.nama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${_rupiahFormat.format(item.hargaEfektif)} x ${item.qty} = ${_rupiahFormat.format(item.subtotal)}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            onPressed: () => _ubahQtyKeranjang(index, -1),
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '${item.qty}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          IconButton(
                            onPressed: () => _ubahQtyKeranjang(index, 1),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLowest,
            border: Border(
              top: BorderSide(color: Theme.of(context).dividerColor),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _metodePembayaran,
                      decoration: const InputDecoration(
                        labelText: 'Metode Bayar',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'TUNAI', child: Text('TUNAI')),
                        DropdownMenuItem(value: 'QRIS', child: Text('QRIS')),
                        DropdownMenuItem(
                          value: 'TRANSFER',
                          child: Text('TRANSFER'),
                        ),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() {
                          _metodePembayaran = val;
                          if (val == 'TUNAI' && _bayarController.text.isEmpty) {
                            _bayarController.text =
                                _totalBelanja.toInt().toString();
                          }
                        });
                      },
                    ),
                  ),
                  if (_metodePembayaran == 'TUNAI') ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _bayarController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Nominal Bayar',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              _rowRingkasan('Total Item', '$_totalItem pcs'),
              _rowRingkasan(
                'Total Belanja',
                _rupiahFormat.format(_totalBelanja),
                isBold: true,
              ),
              if (_metodePembayaran == 'TUNAI')
                _rowRingkasan(
                  'Kembalian',
                  _rupiahFormat.format(_nominalKembali),
                  isBold: true,
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _isMenyimpan ? null : _prosesSimpanTransaksi,
                  icon: _isMenyimpan
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.point_of_sale),
                  label: Text(
                    _isMenyimpan ? 'Menyimpan...' : 'Simpan Transaksi',
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}