// Model data representasi entitas Karyawan pada SmartKasir[cite: 3]
class Karyawan {
  // 1. ATRIBUT ENTITAS KARYAWAN[cite: 3]
  final int? id;
  final String namaKaryawan;
  final String pin;
  final String peran;

  // 2. KONSTRUKTOR MODEL KARYAWAN[cite: 3]
  const Karyawan({
    this.id,
    required this.namaKaryawan,
    required this.pin,
    required this.peran,
  });

  // 3. METODE SERIALISASI (Dart Object -> Map<String, dynamic>)[cite: 3]
  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'nama_karyawan': namaKaryawan,
      'pin': pin,
      'peran': peran,
    };
  }

  // 4. METODE DESERIALISASI (Map<String, dynamic> -> Dart Object)[cite: 3]
  factory Karyawan.fromMap(Map<String, dynamic> map) {
    return Karyawan(
      id: map['id'] as int?,
      namaKaryawan: map['nama_karyawan'] as String,
      pin: map['pin'] as String,
      peran: map['peran'] as String,
    );
  }
}