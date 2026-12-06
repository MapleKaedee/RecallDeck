# Changelog

## Gate 1 — 2026-12-06

### Jadi

- Home: daftar deck dengan jumlah kartu New, Learn, dan Due, serta ringkasan jumlah
  deck dan kartu di header.
- Study: tap deck membuka sesi belajar. Show Answer menampilkan jawaban (bacaan,
  arti, kelas kata, contoh kalimat). Tombol Again, Hard, Good, atau Easy lanjut ke
  kartu berikutnya.
- Finished: muncul setelah kartu demo ketiga. Back to decks kembali ke Home.
- Tampilan terpisah dari data: model di `models.dart`, data demo di
  `demo_data.dart`, dan halaman menerima data lewat constructor.
- `flutter test` (4 test) lulus, dan `flutter build apk --debug` berhasil.

### Macet

- Ringkasan untuk 1 deck tampil "1 decks · 1 cards". Dugaan penyebab:
  `deckSummary` selalu memakai bentuk jamak. Fungsi ini sudah dipisah agar bisa
  dites, tetapi test dan perbaikannya ditunda karena fokus pindah ke halaman Study.

### Keputusan

`StudyPage` menerima daftar kartu lewat constructor (`StudyPage(deck: ...,
cards: ...)`), bukan membaca `demoCards` langsung. Alasan: halaman tidak terikat
ke satu sumber data, sehingga di gate berikutnya data demo bisa diganti data dari
server tanpa mengubah widget. Alternatif yang ditolak: membaca `demoCards` global
di dalam `StudyPage`. Cara itu lebih singkat, tetapi tampilan jadi bergantung
langsung pada data demo.

### AI

- Bagian yang dibantu AI:
  - Kode mix. Saya tulis sendiri dan juga hasil dari AI. AI juga berperan sebagai mentor: memecah halaman
    Home, Study, dan pemisahan data dari tampilan menjadi tugas kecil, menjelaskan konsep Flutter (Navigator,
    StatefulWidget dan `setState`, `Expanded`, `FilledButton.styleFrom`),
    membacakan ukuran dan warna dari desain FigCraft, dan memeriksa kode saya.
  - Isi tiga kartu demo (勉強, 先生, 食べる) diberikan oleh AI.
  - Ditulis langsung oleh AI: setup Nix (`flake.nix`, `nix/`, `env.md`; saya pakai untuk menyediakan Flutter), setup Android (`android/`), dan
    draf CHANGELOG ini.
- Prompt kunci: "aku ingin langsung lanjut ke halaman study dulu. Aku ingin membuat
  video demo alur dari recalldeck. Karena halaman study adalah tempat utama
  recalldeck digunakan. Kamu bisa lihat halaman study di figcraft app lewat mcp"
- Yang saya ubah manual:
  - Menambahkan `padding: EdgeInsets.zero` pada tombol rating sebelum diarahkan
    AI, agar teks "< 10 min" dan "Again" muat di tombol yang sempit.
