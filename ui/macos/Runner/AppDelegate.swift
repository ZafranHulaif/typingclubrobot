import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    IconRefresh.atLaunch()
    CursorGuard.install()
  }
}

/// Ikon app sesudah update: macOS menyimpan ikon lama di cache (Finder &
/// Dock tetap logo Flutter walau bundle sudah berisi ikon baru, laporan
/// 29 Nov). Skrip update baru menyegarkannya, tapi skrip itu ditulis app
/// LAMA (yang belum punya langkah ini). Jadi app sendiri menyegarkan
/// sekali per versi, dan ikon Dock selama jalan dibaca langsung dari file.
enum IconRefresh {
  static func atLaunch() {
    let b = Bundle.main
    // NSImage(named: "AppIcon") = nil utk set ikon app (4.1.7 tak berefek)
    if let u = b.url(forResource: "AppIcon", withExtension: "icns"),
       let img = NSImage(contentsOf: u) {
      NSApp.applicationIconImage = img
    }
    let info = b.infoDictionary ?? [:]
    let ver = "\(info["CFBundleShortVersionString"] ?? "")+\(info["CFBundleVersion"] ?? "")"
    let key = "tbIconRefreshedFor"
    guard UserDefaults.standard.string(forKey: key) != ver else { return }
    UserDefaults.standard.set(ver, forKey: key)
    let path = b.bundlePath
    DispatchQueue.global(qos: .utility).async {
      MoveToApps.run("/usr/bin/touch", [path])
      MoveToApps.run("/System/Library/Frameworks/CoreServices.framework/Frameworks/"
        + "LaunchServices.framework/Support/lsregister", ["-f", path])
      DispatchQueue.main.async { NSWorkspace.shared.noteFileSystemChanged(path) }
      CursorGuard.note("ikon: cache ikon disegarkan untuk versi \(ver)")
    }
  }
}

/// Kursor berkedip hilang selama bot mengetik (laporan 29 Nov, 2x). Tombol
/// bot bisa membuat AppKit/WebKit menyembunyikan kursor spt saat user
/// mengetik. Selama 1 dtk sesudah tombol BOT: semua jalur sembunyi
/// (setHiddenUntilMouseMoves:YES, +hide dan unhide pasangannya)
/// diabaikan. Juga dicatat ke bot.log ([Mac] kursor ...) supaya laporan
/// berikutnya menunjukkan jalur mana yang sebenarnya dipakai.
enum CursorGuard {
  /// sampai kapan (systemUptime) penyembunyian kursor diabaikan
  static var botUntil: TimeInterval = 0
  /// kirim teks ke bot.log (diisi WebHost saat tombol pertama)
  static var sink: ((String) -> Void)? {
    didSet { flush() }
  }
  private static var pending: [String] = []
  private static var done = false
  private static var c: [String: Int] = [:]
  private static var lastReport: TimeInterval = 0
  private static var reports = 0
  /// +hide yang diabaikan: unhide pasangannya ikut diabaikan (seimbang)
  static var pendingUnhide = 0

  static var botTyping: Bool { ProcessInfo.processInfo.systemUptime < botUntil }

  static func count(_ k: String) { c[k, default: 0] += 1 }

  static func note(_ t: String) {
    DispatchQueue.main.async {
      pending.append(t)
      flush()
    }
  }

  private static func flush() {
    guard let s = sink else { return }
    for t in pending { s(t) }
    pending.removeAll()
  }

  static func botKey() {
    let t = ProcessInfo.processInfo.systemUptime
    botUntil = t + 1.0
    if lastReport == 0 { lastReport = t }
    // ringkasan tiap 20 dtk mengetik, maks 6x per jalan app
    if t - lastReport >= 20 && reports < 6 {
      lastReport = t
      reports += 1
      let isi = c.keys.sorted().map { "\($0)=\(c[$0]!)" }.joined(separator: " ")
      note("kursor 20 dtk: " + (isi.isEmpty ? "tak ada panggilan sembunyi/ganti kursor" : isi))
      c.removeAll()
    }
  }

  static func install() {
    guard !done else { return }
    done = true
    var ok: [String] = []
    func tukarKelas(_ a: Selector, _ b: Selector, _ nama: String) {
      guard let x = class_getClassMethod(NSCursor.self, a),
            let y = class_getClassMethod(NSCursor.self, b) else { return }
      method_exchangeImplementations(x, y)
      ok.append(nama)
    }
    tukarKelas(#selector(NSCursor.setHiddenUntilMouseMoves(_:)),
               #selector(NSCursor.tb_setHiddenUntilMouseMoves(_:)), "hiddenUntil")
    tukarKelas(#selector(NSCursor.hide), #selector(NSCursor.tb_hide), "hide")
    tukarKelas(#selector(NSCursor.unhide), #selector(NSCursor.tb_unhide), "unhide")
    if let x = class_getInstanceMethod(NSCursor.self, #selector(NSCursor.set)),
       let y = class_getInstanceMethod(NSCursor.self, #selector(NSCursor.tb_set)) {
      method_exchangeImplementations(x, y)
      ok.append("set")
    }
    note("kursor: penjaga terpasang (\(ok.joined(separator: ",")))")
  }
}

extension NSCursor {
  // sesudah ditukar, nama tb_* menunjuk ke implementasi asli
  @objc class func tb_setHiddenUntilMouseMoves(_ flag: Bool) {
    if flag && CursorGuard.botTyping {
      CursorGuard.count("hiddenUntil-diabaikan")
      return
    }
    if flag { CursorGuard.count("hiddenUntil-lolos") }
    tb_setHiddenUntilMouseMoves(flag)
  }

  @objc class func tb_hide() {
    if CursorGuard.botTyping {
      CursorGuard.count("hide-diabaikan")
      CursorGuard.pendingUnhide += 1
      return
    }
    CursorGuard.count("hide-lolos")
    tb_hide()
  }

  @objc class func tb_unhide() {
    if CursorGuard.pendingUnhide > 0 {
      CursorGuard.pendingUnhide -= 1
      return
    }
    tb_unhide()
  }

  @objc func tb_set() {
    if CursorGuard.botTyping {
      let k = self == NSCursor.arrow ? "arrow" : self == NSCursor.iBeam ? "ibeam" : "lain"
      CursorGuard.count("set-" + k)
    }
    tb_set()
  }
}

// Pindah ke folder Applications saat app dibuka dari tempat sementara.
//
// Dari .dmg (read-only) atau dari Downloads (app belum ditandatangani =
// macOS menjalankannya dari salinan tersembunyi read-only, 'App
// Translocation'), pembaruan otomatis tidak bisa menukar app. Jadi sekali
// di awal: tanya, salin ke /Applications (atau ~/Applications kalau bukan
// admin), buang tanda karantina salinannya, hapus yang di Downloads / lepas
// .dmg-nya, lalu buka lagi dari tempat baru. Pola sama dgn pustaka LetsMove.
//
// TB_NO_MOVE=1: lewati (uji). TB_MOVE_AUTO=1: tanpa dialog (uji CI).

enum MoveToApps {
  /// Dipanggil paling awal (applicationWillFinishLaunching). Kalau app
  /// dipindah, proses ini keluar dan app dibuka ulang dari tempat baru.
  static func checkAtLaunch() {
    let env = ProcessInfo.processInfo.environment
    if env["TB_NO_MOVE"] == "1" || env["TB_SELFTEST"] != nil { return }
    let here = Bundle.main.bundleURL.resolvingSymlinksInPath()
    let asal = originalURL(of: here)
    guard needsMove(here: here.path, original: asal.path) else { return }
    if env["TB_MOVE_AUTO"] != "1" && !ask() { return }
    do {
      try move(from: here, original: asal)
    } catch {
      let a = NSAlert()
      a.messageText = "TypingBot gagal dipindah"
      a.informativeText = "Seret TypingBot ke folder Applications sendiri ya, lalu buka dari sana.\n\n\(error.localizedDescription)"
      a.runModal()
    }
  }

  static func needsMove(here: String, original: String) -> Bool {
    if here.hasPrefix("/Applications/") { return false }
    let home = FileManager.default.homeDirectoryForCurrentUser.path
    if here.hasPrefix(home + "/Applications/") { return false }
    return here.hasPrefix("/Volumes/") || here.contains("/AppTranslocation/") ||
      original.hasPrefix(home + "/Downloads/") || original.hasPrefix(home + "/Desktop/")
  }

  static func ask() -> Bool {
    let a = NSAlert()
    a.messageText = "Pindahkan TypingBot ke folder Applications?"
    a.informativeText = "Dari sini pembaruan otomatis tidak bisa dipasang. TypingBot akan dipindah ke Applications lalu dibuka lagi."
    a.addButton(withTitle: "Pindahkan")
    a.addButton(withTitle: "Nanti")
    NSApp.activate(ignoringOtherApps: true)
    return a.runModal() == .alertFirstButtonReturn
  }

  static func move(from here: URL, original: URL) throws {
    let fm = FileManager.default
    let sys = URL(fileURLWithPath: "/Applications")
    let dir = fm.isWritableFile(atPath: sys.path)
      ? sys
      : fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let dest = dir.appendingPathComponent("TypingBot.app")
    if fm.fileExists(atPath: dest.path) {
      // versi lama di Applications: ke Tempat Sampah (bisa dipulihkan)
      do { try fm.trashItem(at: dest, resultingItemURL: nil) } catch { try fm.removeItem(at: dest) }
    }
    try fm.copyItem(at: here, to: dest)
    // tanda karantina ikut tersalin = macOS menyembunyikan lagi salinannya
    run("/usr/bin/xattr", ["-dr", "com.apple.quarantine", dest.path])

    var lepas = ""
    if original.path.hasPrefix("/Volumes/") {
      // /Volumes/<nama>/TypingBot.app -> lepas /Volumes/<nama> sesudah keluar
      let parts = original.path.split(separator: "/")
      if parts.count >= 2 { lepas = "/Volumes/\(parts[1])" }
    } else {
      try? fm.trashItem(at: original, resultingItemURL: nil)
    }
    // buka lagi dari tempat baru begitu proses ini selesai
    let pid = ProcessInfo.processInfo.processIdentifier
    var sh = "while kill -0 \(pid) 2>/dev/null; do sleep 0.2; done; /usr/bin/open -n \(q(dest.path))"
    if !lepas.isEmpty { sh += "; /usr/bin/hdiutil detach \(q(lepas)) -quiet || true" }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/bin/sh")
    p.arguments = ["-c", sh]
    try p.run()
    exit(0)
  }

  /// Jalur asli app yang dijalankan lewat App Translocation (fungsi
  /// Security.framework yang juga dipakai LetsMove; tak ada = jalur ini).
  static func originalURL(of url: URL) -> URL {
    guard url.path.contains("/AppTranslocation/"),
          let h = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_LAZY),
          let f = dlsym(h, "SecTranslocateCreateOriginalPathForURL") else { return url }
    typealias Fn = @convention(c) (CFURL, UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Unmanaged<CFURL>?
    let fn = unsafeBitCast(f, to: Fn.self)
    guard let r = fn(url as CFURL, nil) else { return url }
    return r.takeRetainedValue() as URL
  }

  static func q(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

  @discardableResult
  static func run(_ exe: String, _ args: [String]) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    do { try p.run() } catch { return -1 }
    p.waitUntilExit()
    return p.terminationStatus
  }
}
