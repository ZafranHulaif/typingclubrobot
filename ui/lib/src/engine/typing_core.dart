// Port engine/typing_core.py: mesin ketik CDP (jeda, burst, verifikasi),
// deteksi user asli, anti-pause, layar skor.
part of 'engine.dart';

/// Tombol lanjut layar skor menurut teksnya (lihat _clickNextText).
const nextTextJs = r'''
const want = {'next': 1, 'continue': 1, 'move on': 1, 'next lesson': 1};
for (const el of document.querySelectorAll('button, a, [role="button"], [class*="btn" i], [class*="button" i]')) {
  let t = '';
  try { t = (el.innerText || '').trim().toLowerCase(); } catch (e) {}
  if (!want[t]) continue;
  try { if (el.closest('.typable, .token_unit, [class*="premium" i], [class*="upsell" i], [class*="paywall" i], [class*="checkout" i], [class*="stripe" i]')) continue; } catch (e) {}
  const r = el.getBoundingClientRect();
  if (!(r.width > 0 && r.height > 0) || r.bottom < 0 || r.top > innerHeight) continue;
  return {x: r.x + r.width / 2, y: r.y + r.height / 2, t: t};
}
return null;
''';

extension TypingCore on Engine {
  /// Lepas modifier yang mungkin nyangkut (sisa Shift dari lesson hold).
  Future<void> clearModifiers() async {
    for (final k in const ['Shift', 'Control', 'Alt', 'Meta']) {
      try {
        await page.keyboard.up(k);
      } catch (_) {}
    }
  }

  /// Jeda per karakter dari target WPM (1 kata = 5 karakter), dikurangi
  /// overhead verifikasi terukur (maks 65% jeda ideal, sisa min 30%).
  double charDelay({bool slow = false, int? wpmCap}) {
    var wpm = st.speedWpm <= 0 ? 400 : st.speedWpm;
    if (wpmCap != null && wpm > wpmCap) wpm = wpmCap;
    if (slow) {
      st.lastCharDelay = uniform(0.14, 0.24);
      return st.lastCharDelay;
    }
    final ideal = 12.0 / wpm;
    final overhead = min(st.loopOverhead, ideal * 0.65);
    final base = max(ideal - overhead, ideal * 0.30);
    st.lastCharDelay = base * uniform(0.85, 1.15);
    return st.lastCharDelay;
  }

  /// Halaman bukan lesson lagi saat mengetik (user ambil alih / webview
  /// ditutup).
  bool lessonGone() {
    if (page.closed) return true;
    final url = page.url;
    return url.isNotEmpty && !url.contains('.play') && !url.contains('/lesson/');
  }

  /// Ketik beberapa karakter dgn pacing internal (tanpa verifikasi di
  /// sela). Overhead CDP per tombol diukur (EMA) lalu dikurangi dari jeda
  /// supaya laju akhir = target.
  Future<bool> typeBurst(String text, {int? wpm}) async {
    try {
      final w = wpm ?? (st.speedWpm > 0 ? st.speedWpm : 140);
      final idealMs = 12000.0 / w;
      final oh = st.burstOverheadMs;
      final ms = max(idealMs - oh, 8.0);
      final kbd = page.keyboard;
      var seg = StringBuffer();
      var nkey = 0;
      final t0 = now;
      Future<void> flush() async {
        if (seg.isEmpty) return;
        final s = seg.toString();
        await kbd.type(s, delayMs: ms);
        nkey += s.length;
        seg = StringBuffer();
      }

      for (final ch in text.split('')) {
        if (ch == '\t') {
          // type() tidak mengirim Tab utk '\t': tekan eksplisit
          await flush();
          await kbd.press('Tab');
          nkey += 1;
          await sleep(ms / 1000.0);
        } else {
          seg.write(ch); // '\n' -> Enter oleh type()
        }
      }
      await flush();
      if (nkey >= 4) {
        final lewat = (now - t0) * 1000.0;
        final ohBaru = min(max(lewat / nkey - ms, 0.0), 45.0);
        st.burstOverheadMs = 0.6 * oh + 0.4 * ohBaru;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ketik per karakter dgn jeda [charDelay]. Berhenti kalau STOP atau
  /// halaman bukan lesson lagi.
  Future<bool> typeChars(String text,
      {int? maxChars, bool slow = false, int? wpmCap}) async {
    final t = maxChars == null || maxChars >= text.length
        ? text
        : text.substring(0, maxChars);
    for (final ch in t.split('')) {
      if (st.stop) return false;
      if (lessonGone()) {
        st.statusUrl = page.url;
        log(page.closed
            ? '[BOT] Browser ditutup saat mengetik - berhenti'
            : '[USER] kamu pindah halaman - bot berhenti mengetik');
        return false;
      }
      try {
        if (ch == '\n') {
          await page.keyboard.press('Enter');
          await sleep(0.03 + 0.02 * rnd.nextDouble());
        } else if (ch == '\t') {
          await page.keyboard.press('Tab');
          await sleep(charDelay(slow: slow, wpmCap: wpmCap));
        } else {
          // spasi wajib type() (keypress/input penuh), bukan press()
          await page.keyboard.type(ch);
          await sleep(charDelay(slow: slow, wpmCap: wpmCap));
        }
      } catch (_) {
        return false;
      }
    }
    return true;
  }

  /// Panggil SEBELUM klik mouse CDP bot: jangan dihitung aktivitas user.
  Future<void> markBotClick([Frame? frame, int ms = 900]) async {
    await runJs('window.__tb_ignore = Date.now() + $ms; return 1;',
        frame ?? page.mainFrame);
  }

  /// User asli aktif dalam [batas] detik terakhir? (cache 0.5 dtk)
  Future<bool> userActive([double batas = 2.0]) async {
    final t = now;
    if (t - st.userWatchT < 0.5) return st.userWatchElapsed < batas;
    st.userWatchT = t;
    var terbaik = 1e9;
    try {
      for (final fr in await edclubFrames()) {
        final v = await runJs(userWatchJs, fr);
        if (v is! num) continue;
        // aktivitas sebelum serah-terima (klik user membuka level,
        // blur saat menekan Mulai/Lanjut di app) bukan 'user aktif'
        if (st.handOverT > 0 && t - v <= st.handOverT + 0.25) continue;
        if (v < terbaik) terbaik = v.toDouble();
      }
    } catch (_) {}
    st.userWatchElapsed = terbaik;
    return terbaik < batas;
  }

  /// User baru saja menyerahkan kendali ke bot (Mulai, Lanjut, kembali
  /// dari popup app). Semua aktivitas user SEBELUM saat ini diabaikan
  /// oleh [userActive] (jam Dart, jadi berlaku di semua frame tanpa
  /// mengubah JS), dan status 'menunggu user' dibersihkan. Sinkron:
  /// aman dipanggil dari UI kapan pun, juga saat mesin belum jalan.
  void handOver() {
    st.handOverT = now;
    st.userWatchT = 0;
    st.userWatchElapsed = 1e9;
    st.userLepas = false;
    st.waitUserUrl = '';
    st.waitUserT = 0;
    st.askNextLevel = false;
    st.stallUserNote = false;
  }

  /// User sedang menjelajah di luar lesson: tunggu; > 2 menit -> UI
  /// menanyakan lanjut/stop.
  Future<void> waitForUser(String url) async {
    if (st.waitUserUrl != url) {
      st.waitUserUrl = url;
      st.waitUserT = now;
      log('[USER] kamu sedang memakai browser bot - bot menunggu '
          '(lanjut otomatis begitu kamu diam / buka lesson)');
    } else if (now - st.waitUserT > 120 && !st.askNextLevel) {
      st.askNextLevel = true;
    }
    await sleep(0.5);
  }

  void userIdleAgain(String url) {
    if (st.waitUserUrl.isNotEmpty) {
      st.waitUserUrl = '';
      st.waitUserT = 0;
      st.askNextLevel = false;
      log('[USER] halaman tenang - bot lanjut bekerja.');
    }
  }

  /// Enter utk menu skor: maks 3x per 6 dtk, lalu jeda 15 dtk.
  Future<bool> pressEnterGuarded() async {
    final t = now;
    st.enterTimes.removeWhere((x) => !(t - x < 6));
    if (st.enterTimes.length >= 3) {
      log('[Skor] Enter berulang tanpa efek, jeda 15 detik');
      st.enterTimes
        ..clear()
        ..add(t + 15);
      return false;
    }
    if (st.enterTimes.isNotEmpty && st.enterTimes.first > t) return false;
    st.enterTimes.add(t);
    try {
      await page.keyboard.press('Enter');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Layar skor: Enter dulu; kalau berulang tanpa efek, klik tombol
  /// lanjut dgn mouse CDP sungguhan.
  Future<bool> advanceScoreScreen() async {
    // hasil < 5 bintang: 'Try again' (Enter) + 'Move on' -> klik Move on
    var adaRetry = false;
    for (final fr in await edclubFrames()) {
      final r = await runJs(moveOnJs, fr);
      if (r is! Map) continue;
      if (r['x'] != null) {
        try {
          final off = await page.frameOffset(fr);
          await markBotClick(fr);
          await page.mouse.click((r['x'] as num) + off.x, (r['y'] as num) + off.y);
          log("[Skor] tombol 'Move on' diklik");
          return true;
        } catch (_) {}
      }
      if (_truthy(r['retry'])) adaRetry = true;
    }
    // macOS: klik tombol lanjut dulu (Enter bisa terantar ke lesson
    // berikutnya = huruf salah di awal, laporan 29 Nov). Tombolnya baru
    // muncul ~1 dtk sesudah layar skor (4.1.7: dicek sekali saja -> 6 dari
    // 7 layar tetap Enter, satu huruf salah lagi): tunggu sampai 4 dtk.
    if (clickToAdvance) {
      final batas = now + 4;
      while (now < batas) {
        if (st.stop) return false;
        if (await _clickNextText() || await _clickContinue()) return true;
        await sleep(0.25);
      }
    }
    // Enter di layar ini = ulang lesson, jangan
    if (!adaRetry && await pressEnterGuarded()) {
      log('[Skor] Enter ditekan');
      return true;
    }
    return _clickContinue();
  }

  /// Tombol bertuliskan persis 'next' / 'continue' / 'move on' (tag apa
  /// saja yang bisa diklik, spt penutup pop-up) -> klik mouse sungguhan.
  Future<bool> _clickNextText() async {
    final r = await runJs(nextTextJs, page.mainFrame);
    if (r is! Map) return false;
    try {
      await markBotClick();
      await page.mouse.click(r['x'] as num, r['y'] as num);
      log("[Skor] klik lanjut via mouse: '${r['t']}'");
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Klik tombol lanjut layar skor dgn mouse sungguhan.
  Future<bool> _clickContinue() async {
    for (final (sel, teks) in const [
      ('.navbar-continue', null),
      ('a.navbar-continue', null),
      ('.lesson-complete button.btn-primary', null),
      ('button.continue', null),
      ('button', 'next'),
      ('button', 'continue'),
    ]) {
      try {
        final loc = page.locator(sel, hasText: teks);
        if (await loc.count() == 0 || !await loc.first.isVisible()) continue;
        await markBotClick();
        await loc.first.click(timeout: 1.5);
        log('[Skor] klik lanjut via mouse: $sel${teks == null ? '' : " '$teks'"}');
        return true;
      } catch (_) {
        continue;
      }
    }
    return false;
  }

  /// Fokus internal frame (window.focus + body.focus), TANPA klik.
  Future<void> focusFrame(Frame frame) => runJs(focusFrameJs, frame);

  /// Anti-pause di semua frame. True kalau banner diklik.
  Future<bool> keepAliveFrames() async {
    var clicked = false;
    for (final fr in await edclubFrames()) {
      if (await runJs(antiPauseJs, fr) == 'banner') clicked = true;
    }
    return clicked;
  }

  Future<void> keepAliveQuiet(Frame frame) => runJs(quietAliveJs, frame);

  /// ESC hanya kalau modal achievement/premium betul2 tampil.
  Future<void> escModalsOnly(Frame frame) async {
    final hint = await runJs(modalHintJs, frame);
    if (hint is Map && (_truthy(hint['achievement']) || _truthy(hint['premium']))) {
      await runJs(escFallbackJs, frame);
      log('[Pop-up] modal ditutup via ESC saat mengetik '
          '(${_truthy(hint['achievement']) ? 'achievement' : 'premium'})');
    }
  }

  /// Sisa teks lesson (token pending). null = tak ada token.
  Future<String?> readRemaining(Frame frame) async {
    final r = await runJs(readRemainingJs, frame);
    return r is String ? r : null;
  }

  Future<int?> countErrors(Frame frame) async {
    final n = await runJs(errCountJs, frame);
    return n is num ? n.toInt() : null;
  }

  /// (sisa, jumlah salah) dalam satu evaluate.
  Future<(String?, int?)> readState(Frame frame) async {
    final r = await runJs(stateJs, frame);
    if (r is! List || r.length != 2) return (null, null);
    return (r[0] is String ? r[0] as String : null, r[1] is num ? (r[1] as num).toInt() : null);
  }
}
