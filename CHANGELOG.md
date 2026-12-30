# Changelog

## Gate 2 — 2026-12-30

### Jadi

- Perbaikan Gate 1 & environment: memperbaiki bentuk tunggal/jamak pada `deckSummary` ("1 deck · 1 card") beserta `test/deck_summary_test.dart`, menambahkan `G1.md`, dan membersihkan file konfigurasi Nix yang tidak lagi dipakai.
- Navigasi & manajemen kartu: menambahkan drawer `RecallDeckSidebar`, `CardBrowserPage` (pencarian, filter, multi-seleksi, hapus massal), `CardEditorPage` (tambah/edit kartu), `DeleteDialog`, dan `formatters.dart`.
- Statistik (`StatisticsPage`): menampilkan ringkasan belajar hari ini, recall rate, breakdown status kartu (New, Learning, Young, Mature), grafik aktivitas review (30 hari / 3 bulan / 1 tahun), progres per deck, dan empty state saat belum ada deck/kartu.
- Penyimpanan offline SQLite & SRS: menambahkan `recalldeck.db` (`AppDatabase` skema v3), `RecallRepository`, dan `SrsScheduler` (Again, Hard, Good, Easy) beserta pencatatan `review_logs` agar belajar berjalan penuh secara offline.
- Katalog online & berbagi deck offline: halaman `DownloadDecksPage` terhubung ke Supabase REST API (`CatalogApiClient`, migrasi tabel katalog + `supabase/seed.sql`), serta ekspor/impor deck offline format `.rdeck` (`DeckPackageCodec`, `DeckFileService`, `ImportDeckDialog`).
- Akun, komunitas & cloud sync: menambahkan autentikasi Supabase (`SupabaseAuthClient`, sesi lokal di SQLite), aktivasi akun baru via kode OTP email (`verifySignupOtp`, `resendSignupOtp`, referensi `supabase/templates/confirm_signup.html`), halaman `AccountPage`, `PublishDeckPage`, `MySubmissionsPage`, `ModerationQueuePage` (admin), serta sinkronisasi cloud dua arah (`CloudSyncService`) dengan indikator status online/offline di Home dan Sidebar.
- Pengalaman Home terbaru (`v1.0.0+2` – `v1.0.0+4`): instalasi baru mulai dengan daftar deck kosong dan empty state (`_EmptyDecksBody`); tombol `+` menjadi expandable speed-dial FAB rata kanan (`Download deck`, `Create deck`, dan pill biru utama `Add card` menggantikan `+`) lengkap dengan scrim dan `PopScope`; dialog `CreateDeckDialog` (validasi duplikat case-insensitive); serta menu tekan-tahan (*hold*) pada deck (`Add card`, `Export deck`, `Delete deck` dengan `DeleteDeckDialog` dan soft-delete).
- Rilis Android & in-app updater: ikon aplikasi Android/Web, `applicationId` `com.maplekaedee.recalldeck`, signing release, **In-App Updater** dari GitHub Releases (`AppUpdater`, `UpdateDialog`, banner update di Home, instalasi APK lewat `FileProvider` di `MainActivity.kt`), skrip `scripts/publish_release.ps1`, dan workflow `.github/workflows/release-apk.yml`.
- Desain UI: seluruh layar dan overlay baru (`22 Deck List – Empty`, `23 Deck List – FAB Expanded`, `24 Create Deck Dialog`, `25 Deck Hold Menu`, `09 Delete Dialog – Deck`, `26 Account – Verify Email (OTP)`, Cloud Sync, dan Community/Admin) sudah diselaraskan di `design/RecallDeck.figcraft`.
- Verifikasi & rilis uji: `flutter analyze` 0 error dan 0 warning (26 `info` bawaan `deprecated_member_use` pada Flutter 3.47+), `flutter test` lulus **86 test** (naik dari 4 test di Gate 1 pada 15 file test), dan APK release bertanda tangan `RecallDeck-v1.0.0+4.apk` telah terbit di GitHub pre-release `test` (commit `38c2e8c`).

### Macet

- Template email OTP di Supabase: untuk mengubah isi HTML *Confirm signup* agar mengirim kode `{{ .Token }}` menggantikan tautan verifikasi, Supabase mewajibkan **Custom SMTP** aktif terlebih dahulu. Kode aplikasi dan referensi `supabase/templates/confirm_signup.html` sudah siap, tetapi setup Custom SMTP dan pembaruan template di dashboard Supabase masih menunggu konfigurasi manual.
- Info deprecate Flutter 3.47+: `flutter analyze` memunculkan 26 catatan `info` (`deprecated_member_use` untuk `package:flutter/material.dart`). Belum dimigrasikan ke `package:material_ui/material_ui.dart` karena tidak menghambat kompilasi maupun pengujian.

### Keputusan

- **Offline-first SQLite dengan soft-delete (`deleted_at`, `dirty`, `sync_id`) dan Cloud Sync opsional:** seluruh deck, kartu, dan `review_logs` ditulis lebih dulu ke SQLite lokal, dan penghapusan deck/kartu memakai *soft-delete* sebelum disinkronkan ke Supabase saat pengguna login. Alasan: belajar tetap berjalan normal tanpa internet dan data yang sudah dihapus tidak kembali muncul saat sinkronisasi. Alternatif yang ditolak: membaca/menulis langsung ke Supabase atau *hard-delete* langsung, karena memecah mode offline dan berisiko menimbulkan konflik sync.
- **Instalasi baru tanpa deck bawaan & aktivasi akun via kode OTP email:** seeding otomatis deck demo dihapus dari `main()` dan dari transisi ke akun cloud kosong, sedangkan aktivasi akun baru dipindah ke input kode OTP di dalam `AccountPage`. Alasan: pengguna baru mulai dari ruang bersih dan verifikasi OTP tidak bergantung pada *deep link* Android. Alternatif yang ditolak: mengisi deck contoh otomatis atau mengandalkan klik tautan email yang sering gagal kembali ke aplikasi.
- **Speed-dial FAB (`Download deck`, `Create deck`, `Add card`) & menu tekan-tahan per deck:** tombol `+` di Home diubah dari bottom sheet menjadi menu pill kanan-bawah, sedangkan aksi khusus per deck (`Add card`, `Export deck`, `Delete deck`) ditempatkan di dialog terpusat saat deck di-hold. Alasan: akses aksi utama lebih cepat tanpa memenuhi daftar deck. Alternatif yang ditolak: bottom sheet biasa.
- **Pre-release bergulir tag `test` terpisah dari tag milestone (`G1`–`G4`):** build APK pengujian diunggah ke tag `test` dengan flag `--prerelease` dan `versionCode` dinaikkan tiap rilis (`1.0.0+1` → `1.0.0+4`). Alasan: tag milestone `G1` tetap berstatus `Latest`, sementara in-app updater tetap bisa memperbarui aplikasi di HP tanpa menghapus data SQLite.

### AI

- Bagian yang dibantu AI:
  - Implementasi fitur Flutter/Dart, skema SQLite + migrasi SQL Supabase, otomasi rilis (`scripts/publish_release.ps1`, `.github/workflows/release-apk.yml`), serta penulisan dan pembaruan unit/widget test (4 → 86 test).
  - Pembaruan desain antarmuka dan interaksi prototipe pada `design/RecallDeck.figcraft` melalui FigCraft MCP (beserta verifikasi visual lewat screenshot sebelum implementasi kode).
  - Penyusunan draf changelog ini berdasarkan riwayat git (`G1..38c2e8c`).
- Prompt kunci:
  - `"Aku pilih full cloud sync, lalu akses UI untuk login sebaiknya di taruh ke home page, di desain yang lama kan ada UI offline dan online, jadi UI atau icon itu munculkan lagi, jadi sebagai penanda sedang di mode offline atau mode online"`
  - `"lalu untuk activation akun baru menggunakan send email tapi methode nya klik link, aku ingin menjadi kode otp, jadi saat membuat akun lalu activation user harus memasukkan kode otp dari email"`
  - `"Sekarang aku ingin muncul menu seperti ini saat deck di hold, untuk sekarang menu nya berisi option add card, export, dan delete deck dulu"`
  - `"Aku ingin tombol + saat di klik tampilan nya seperti ini, icon + saat sudah di klik menjadi option add card, update dulu ui di figcraft baru implementasi ke code"`
- Yang saya ubah / putuskan manual:
  - Migrasi environment ke Windows: memutuskan menghapus seluruh konfigurasi Nix beserta `env.md` (meninjau perubahan terlebih dahulu sebelum commit & push manual), menyiapkan Android Studio/SDK & emulator, menghubungkan MCP FigCraft dan plugin Supabase, serta membuat proyek Supabase `RecallDeck`.
  - Alur desain-dulu & bertahap: memutuskan memakai *dummy data* dulu pada implementasi UI awal sebelum memasang SQLite, membagi fitur katalog dan berbagi deck menjadi 3 fase (katalog REST API → paket `.rdeck` offline → komunitas creator & moderasi), serta selalu memperbarui dan meninjau desain di `design/RecallDeck.figcraft` sebelum masuk ke kode.
  - Keputusan fitur komunitas & Cloud Sync: memilih login **Email & Password** dengan **role-based admin 1 pintu login** (`Moderation Queue` khusus admin), menunda otomasi approve/reject moderasi untuk dipikirkan lebih lanjut, memilih cakupan **Full Cloud Sync** dengan strategi **hybrid auto-sync + tombol Sync manual**, serta memindahkan akses akun dan memunculkan kembali indikator status online/offline pada header Home (`[Sync/Offline]`, `[Account]`, `[More ⋮]`).
  - Identitas aplikasi & strategi rilis pengujian: menyediakan sendiri aset gambar ikon aplikasi RecallDeck, menetapkan kebutuhan **in-app updater** lewat GitHub Releases agar pengujian di ponsel tidak perlu menyalin APK manual, dan memisahkan pre-release bergulir tag `test` dari tag milestone kuliah `G1`–`G4`.
  - Menentukan referensi UI dan cakupan opsi tiap tahap (tangkapan layar empty state, menu hold deck dengan 3 opsi awal, serta desain speed-dial FAB yang mengubah `+` menjadi `Add card` dengan tetap mempertahankan `CardEditorPage`).
  - Mengelola pengaturan proyek Supabase (pengecekan konfigurasi Custom SMTP di dashboard) serta pengujian langsung APK hasil build di perangkat Android melalui pre-release `test`.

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
