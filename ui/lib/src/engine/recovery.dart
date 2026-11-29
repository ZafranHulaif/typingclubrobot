// Port engine/recovery.py: pulihkan halaman macet/kosong. Mode WebView2
// cuma punya SATU halaman: "tab baru" 3.5.x = halaman yang sama.
part of 'engine.dart';

/// Layar gagal muat edclub: {x, y} tombol 'Try Again' (koordinat frame),
/// {btn: false} kalau tombolnya belum ada, null = bukan layar itu.
const loadErrorJs = r'''
const b = document.body;
if (!b) return null;
const t = (b.textContent || '').slice(0, 20000);
if (!/activity didn.?t load/i.test(t)) return null;
const btn = [...document.querySelectorAll('button, a, [role=button]')].find(e => {
  const r = e.getBoundingClientRect();
  return r.width > 0 && r.height > 0 && /^\s*try again\s*$/i.test(e.textContent || '');
});
if (!btn) return {btn: false};
const r = btn.getBoundingClientRect();
return {btn: true, x: r.x + r.width / 2, y: r.y + r.height / 2};
''';

extension Recovery on Engine {
  /// 3.5.x pindah ke tab lain yang punya kerjaan; di app native cuma ada
  /// satu halaman, jadi tidak pernah pindah.
  Future<bool> switchToPlayableTab() async => false;

  /// Layar edclub 'This Activity Didn't Load' (jaringan / server edclub
  /// sesaat, laporan 29 Nov): klik 'Try Again' dgn jeda bertambah. Ini
  /// bukan level rusak: tidak dihitung ke recoveryCounts & level tidak
  /// pernah dilompati karenanya. Tiap 6 percobaan gagal: reload halaman.
  /// True = layar itu sedang ditangani (loop `continue`).
  Future<bool> handleLoadError() async {
    // hanya saat bot diam (layar statis) atau sedang menangani layar ini
    if (st.loadErrSince == 0 && now - st.lastActionTime < 2) return false;
    if (now - st.loadErrCk < 1.0) return st.loadErrSince > 0;
    st.loadErrCk = now;
    Frame? fr;
    Map? info;
    for (final f in allFrames()) {
      final r = await runJs(loadErrorJs, f);
      if (r is Map) {
        fr = f;
        info = r;
        break;
      }
    }
    if (fr == null || info == null) {
      if (st.loadErrSince > 0) {
        log('[MUAT] aktivitas termuat lagi '
            '(${(now - st.loadErrSince).toStringAsFixed(0)} dtk, ${st.loadErrN}x coba lagi)');
        st.loadErrSince = 0;
        st.loadErrLast = 0;
        st.loadErrN = 0;
        st.lastActionTime = now;
      }
      return false;
    }
    if (st.loadErrSince == 0) {
      st.loadErrSince = now;
      log("[MUAT] edclub: 'This Activity Didn't Load' di ${tail(page.url)} - "
          'coba lagi sebentar lagi (bukan level rusak, tidak dilewati)');
    }
    // jangan sampai pemulihan umum (reload / lompat level) ikut jalan
    st.lastActionTime = now;
    const jeda = [3.0, 8.0, 20.0, 45.0];
    final tunggu = jeda[min(st.loadErrN, jeda.length - 1)];
    if (now - max(st.loadErrSince, st.loadErrLast) < tunggu) return true;
    st.loadErrN += 1;
    st.loadErrLast = now;
    if (st.loadErrN % 6 == 0) {
      try {
        await page.reload(timeout: 25);
        log('[MUAT] masih gagal sesudah ${st.loadErrN}x coba lagi - halaman dimuat ulang');
        _resetTyping();
      } catch (e) {
        log('[MUAT] muat ulang gagal: ${_cut('$e', 60)}');
      }
      return true;
    }
    if (!_truthy(info['btn'])) return true;
    try {
      await markBotClick(fr);
      final off = await page.frameOffset(fr);
      await page.mouse.click((info['x'] as num) + off.x, (info['y'] as num) + off.y);
      log("[MUAT] klik 'Try Again' (ke-${st.loadErrN})");
    } catch (e) {
      log("[MUAT] klik 'Try Again' gagal: ${_cut('$e', 60)}");
    }
    return true;
  }

  /// UTAMA: reload halaman yang sama. Level yang 3x dipulihkan tetap mati
  /// = rusak -> lewati sesuai urutan daftar.
  Future<bool> recoverAndRestartLesson() async {
    st.lastRecovery = now;
    // video/intro masih diputar = bukan halaman mati
    try {
      for (final f in allFrames()) {
        if (_truthy(await runJs(mediaPlayingJs, f))) {
          log('[RECOVERY] media masih diputar - reload ditunda');
          st.lastActionTime = now;
          return false;
        }
      }
    } catch (_) {}
    final target = (st.lastUrl.contains('.play') || st.lastUrl.contains('/lesson/'))
        ? st.lastUrl
        : null;
    if (target != null) {
      final n = (st.recoveryCounts[target] ?? 0) + 1;
      st.recoveryCounts[target] = n;
      if (n >= 3) {
        return skipToNextLesson('recovery berulang, level rusak');
      }
      try {
        await page.reload(timeout: 25);
        log('[RECOVERY] reload tab yang sama: ${tail(target)}');
        _resetTyping();
        st.lastUrl = lessonPlayUrl(page.url);
        st.lastActionTime = now;
        return true;
      } catch (e) {
        log('[RECOVERY] reload gagal (${_cut('$e', 60)}) - muat ulang lewat alamat');
      }
      try {
        await page.goto(lessonRouteUrl(target), timeout: 25);
        log('[RECOVERY] muat ulang lesson yang sama: ${tail(target)}');
      } catch (e) {
        log('[RECOVERY] gagal muat ulang: ${_cut('$e', 80)}');
        return false;
      }
      return _finishRecovery();
    }
    log('[RECOVERY] Halaman macet/kosong, membuka ulang...');
    // rentang aktif: kembali ke level sesi, bukan level terdepan akun
    var lanjut = 0;
    if (st.rangeReady && (st.levelStart > 1 || st.levelEnd > 0)) {
      lanjut = max(st.levelStart, st.rangeMaxSeen);
    }
    if (lanjut > 0 && levels.map.containsKey('$lanjut')) {
      try {
        await page.goto(levels.urlFor(lanjut), timeout: 25);
        log('[RECOVERY] kembali ke level $lanjut sesi ini');
        await _finishRecovery();
        return true;
      } catch (e) {
        log('[RECOVERY] gagal kembali ke level $lanjut (${_cut('$e', 60)}) - coba daftar');
      }
    }
    try {
      await page.goto(listUrl, timeout: 20);
    } catch (e) {
      log('[RECOVERY] gagal buka daftar: ${_cut('$e', 80)}');
      return false;
    }
    try {
      await page.waitForSelector('div.lsn_name', timeout: 15);
    } catch (_) {}
    dynamic clicked;
    try {
      clicked = await page.evaluate(recoveryListClickJs);
    } catch (_) {}
    if (!_truthy(clicked)) {
      log('[RECOVERY] baris pelajaran tidak ditemukan');
      return false;
    }
    log('[RECOVERY] membuka pelajaran: $clicked');
    return _finishRecovery();
  }

  void _resetTyping() {
    st.lastTypedText = '';
    st.stdLastRem = null;
    st.stdAttempts = 0;
  }

  Future<bool> _finishRecovery() async {
    for (var i = 0; i < 15; i++) {
      await sleep(1.0);
      if (lessonPlayUrl(page.url).contains('.play') || st.stop) break;
    }
    st.lastTypedText = '';
    st.lastUrl = lessonPlayUrl(page.url);
    st.lastActionTime = now;
    return true;
  }
}

String _cut(String s, int n) => s.length > n ? s.substring(0, n) : s;
