// Kerangka: bar atas (kontrol langsung) + banner (kalau perlu) +
// panel Rencana kiri (bisa dilipat) + halaman edclub.
// Panel & popup menimpa halaman lewat lubang di jendela WebView2
// (lihat widgets/web_layer.dart).
import 'package:material_ui/material_ui.dart';

import '../bridge/bridge.dart';
import '../state/store.dart';
import '../theme/theme.dart';
import 'menus.dart';
import 'plan.dart';
import 'plan_editor.dart';
import 'rule_editor.dart';
import 'web_area.dart';
import 'widgets/common.dart';
import 'widgets/logo.dart';
import 'widgets/web_layer.dart';

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return Scaffold(
      body: AnimatedSwitcher(
        duration: Motion.drawer,
        child: !s.everOnline
            ? const _Connecting(key: ValueKey('conn'))
            : Column(key: const ValueKey('app'), children: [
                const _TopBar(),
                const _Banners(),
                const Expanded(
                  child: Stack(fit: StackFit.expand, children: [
                    Positioned.fill(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
                        child: WebArea(),
                      ),
                    ),
                    // panel Rencana menimpa halaman (tidak mendorongnya):
                    // halaman dilubangi di kotak panel (WebHole)
                    _PlanDrawer(),
                    // lembar editor rencana, di samping panel
                    _EditorSlot(),
                  ]),
                ),
              ]),
      ),
    );
  }
}

/// Panel Rencana yg meluncur dari kiri DI ATAS halaman.
class _PlanDrawer extends StatefulWidget {
  const _PlanDrawer();
  @override
  State<_PlanDrawer> createState() => _PlanDrawerState();
}

class _PlanDrawerState extends State<_PlanDrawer>
    with SingleTickerProviderStateMixin {
  static const lebar = 296.0;
  late final _a = AnimationController(
      vsync: this, duration: Motion.drawer, reverseDuration: Motion.medium);
  bool? _buka;

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final c = Theme.of(context).colorScheme;
    if (_buka != s.planOpen) {
      if (_buka == null) {
        _a.value = s.planOpen ? 1 : 0;
      } else if (s.planOpen) {
        _a.forward();
      } else {
        _a.reverse();
      }
      _buka = s.planOpen;
    }
    return AnimatedBuilder(
      animation: _a,
      builder: (_, child) {
        // tertutup penuh = tidak ada di pohon (lubang ikut hilang)
        if (_a.value == 0) {
          return const Positioned(left: 0, top: 0, width: 0, height: 0, child: SizedBox());
        }
        final t = Motion.drawerCurve.transform(_a.value);
        return Positioned(
          left: 12 - (lebar + 12) * (1 - t),
          top: 0,
          bottom: 12,
          width: lebar,
          child: child!,
        );
      },
      child: WebHole(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: c.outlineVariant),
          ),
          child: const Padding(
            padding: EdgeInsets.only(top: 12),
            child: PlanPanel(),
          ),
        ),
      ),
    );
  }
}

/// Tempat lembar editor: kanan panel Rencana, lebar maks 680. Jendela
/// sempit = menimpa panel juga.
class _EditorSlot extends StatelessWidget {
  const _EditorSlot();

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(builder: (_, box) {
        const kiriPanel = 12 + _PlanDrawerState.lebar + 8;
        final muat = box.maxWidth - kiriPanel - 12 >= 400;
        final left = muat ? kiriPanel : 12.0;
        final w = (box.maxWidth - left - 12).clamp(0.0, 860.0);
        return Stack(children: [
          Positioned(
            left: left,
            top: 0,
            bottom: 12,
            width: w,
            child: const PlanEditorSheet(),
          ),
        ]);
      }),
    );
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting({super.key});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const KeycapLogo(size: 56, blinking: true),
        const SizedBox(height: 18),
        Text('Menyiapkan bot...',
            style: t.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
      ]),
    );
  }
}

// ------------------------------------------------------------- bar atas
class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return SizedBox(
      height: 60,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: KeycapLogo(size: 22, blinking: s.phase == 'running'),
          ),
          const SizedBox(width: 6),
          BarButton(
            selected: s.planOpen,
            onTap: s.togglePlan,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('Rencana',
                  style: Theme.of(context).textTheme.labelLarge!.copyWith(
                      color: Theme.of(context).colorScheme.onSurface)),
              const SizedBox(width: 2),
              AnimatedRotation(
                turns: s.planOpen ? 0.5 : 0,
                duration: Motion.short,
                curve: Motion.out,
                child: const Icon(Icons.chevron_right_rounded),
              ),
            ]),
          ),
          const SizedBox(width: 8),
          const _Capsule(),
          const SizedBox(width: 8),
          // mode + target bintang + kecepatan jadi satu kontrol
          const _ModeControl(),
          const Spacer(),
          const MuteButton(),
          const SizedBox(width: 2),
          const ReportButton(),
          const SizedBox(width: 2),
          const AccountButton(),
          AnimatedSize(
            duration: Motion.medium,
            curve: Motion.out,
            child: s.update['available'] == true
                ? const Padding(
                    padding: EdgeInsets.only(left: 4), child: UpdateButton())
                : const SizedBox.shrink(),
          ),
        ]),
      ),
    );
  }
}

/// Satu tombol: Mulai <-> Stop (berubah bentuk, bukan dua tombol).
class _RunButton extends StatelessWidget {
  const _RunButton();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final stopping = s.phase == 'stopping';
    final run = s.busy;
    final enabled = s.online && s.licensed && !stopping;
    final bg = !enabled
        ? c.surfaceContainerHigh
        : run
            ? c.errorContainer
            : c.primary;
    final fg = !enabled
        ? c.onSurfaceVariant
        : run
            ? c.onErrorContainer
            : c.onPrimary;
    final Widget isi = stopping
        ? Row(key: const ValueKey('stopping'), mainAxisSize: MainAxisSize.min, children: [
            SizedBox.square(
                dimension: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
            const SizedBox(width: 8),
            Text('Berhenti...', style: t.labelLarge!.copyWith(color: fg)),
          ])
        : Row(key: ValueKey(run), mainAxisSize: MainAxisSize.min, children: [
            Icon(run ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 20, color: fg),
            const SizedBox(width: 6),
            Text(run ? 'Stop' : 'Mulai', style: t.labelLarge!.copyWith(color: fg)),
          ]);
    return Press(
      enabled: enabled,
      child: AnimatedContainer(
        duration: Motion.short,
        curve: Motion.out,
        height: 32,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(Radii.md),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.md),
            onTap: enabled ? s.toggleRun : null,
            child: AnimatedSize(
              duration: Motion.short,
              curve: Motion.out,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 16, 0),
                child: Center(
                  child: AnimatedSwitcher(
                    duration: Motion.short,
                    switchInCurve: Motion.out,
                    transitionBuilder: (ch, a) => FadeTransition(
                      opacity: a,
                      child: ScaleTransition(
                          scale: Tween(begin: 0.9, end: 1.0).animate(a), child: ch),
                    ),
                    child: isi,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kapsul kontrol: tombol Mulai/Stop + status + level + bintang dalam
/// SATU wadah, dgn garis progres level di tepi bawah (seperti pemutar musik).
class _Capsule extends StatelessWidget {
  const _Capsule();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final look = phaseLook(context, s);
    final prog = s.phase == 'running'
        ? ((s.level['progress'] as num?)?.toDouble() ?? 0)
        : 0.0;
    final redup = t.bodyMedium!.copyWith(
        color: c.onSurfaceVariant,
        fontFeatures: const [FontFeature.tabularFigures()]);
    final paused = s.phase == 'paused';
    final String? info = switch (s.phase) {
      'waiting' => switch (s.bot['wait']) {
          'pick' => 'buka level di halaman',
          'login' => 'login dulu di halaman',
          _ => null,
        },
      'paused' => 'kamu buka halaman lain',
      _ => s.busy && s.levelNum > 0 ? 'Level ${s.levelNum}' : null,
    };

    final Widget kata = s.flash != null
        // lebar dibatasi: pesan panjang dulu mendorong bar atas melebar
        ? ConstrainedBox(
            key: ValueKey('f${s.flash}'),
            constraints: const BoxConstraints(maxWidth: 420),
            child: Tip(
              message: s.flash!,
              child: Text(s.flash!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: t.bodyMedium!
                      .copyWith(color: s.flashError ? c.error : c.onSurface)),
            ),
          )
        : Row(key: ValueKey('st${look.label}$info'), mainAxisSize: MainAxisSize.min, children: [
            StatusDot(color: look.color, pulse: look.live),
            const SizedBox(width: 6),
            Text(look.label, style: t.titleSmall!.copyWith(color: look.color)),
            if (info != null) ...[
              Text('  ·  ', style: redup),
              Text(info, style: redup),
            ],
            if (paused) ...[
              const SizedBox(width: 8),
              SizedBox(
                height: 28,
                child: Press(
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        visualDensity: VisualDensity.compact),
                    onPressed: s.resume,
                    child: const Text('Lanjut'),
                  ),
                ),
              ),
            ],
          ]);

    return Container(
      height: 40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.outlineVariant),
      ),
      child: Stack(children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(3), child: _RunButton()),
          const SizedBox(width: 10),
          AnimatedSize(
            duration: Motion.short,
            curve: Motion.out,
            alignment: Alignment.centerLeft,
            child: AnimatedSwitcher(
              duration: Motion.short,
              switchInCurve: Motion.out,
              layoutBuilder: (cur, prev) => Stack(
                  alignment: Alignment.centerLeft, children: [...prev, ?cur]),
              child: kata,
            ),
          ),
          const SizedBox(width: 14),
        ]),
        // garis progres level, menyatukan tombol & status
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: AnimatedOpacity(
            duration: Motion.short,
            opacity: s.phase == 'running' ? 1 : 0,
            child: SmoothProgress(value: prog, height: 2,
                color: c.primary.withValues(alpha: 0.8)),
          ),
        ),
      ]),
    );
  }
}

/// Kapsul saat rencana jalan: target level ini. Pola/acak: target yang
/// sudah ditentukan untuk level ini, kalau belum = ringkasan aturannya.
class _PlanTarget extends StatelessWidget {
  const _PlanTarget(this.seg);
  final Segment seg;

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final c = Theme.of(context).colorScheme;
    final cur = s.curTarget;
    final kini = cur != null && cur['level'] == s.levelNum && s.levelNum > 0;
    if (!kini) {
      return seg.rule.variable
          ? RuleSummary(seg.rule, size: 13)
          : StarRow(seg.stars, silver: seg.silver, size: 13);
    }
    final code = (cur['code'] as num).toInt();
    final game = gameKinds.contains(cur['kind']);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (game || seg.rule.variable)
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: Icon(
              game
                  ? Icons.sports_esports_rounded
                  : seg.rule.type == 'pattern'
                      ? Icons.repeat_rounded
                      : Icons.shuffle_rounded,
              size: 13,
              color: c.onSurfaceVariant),
        ),
      StarRow(starsOfCode(code), silver: silverOfCode(code), size: 13),
    ]);
  }
}

// ------------------------------------------------------------- mode
/// Satu kontrol: mode (Rencana / Bebas / Manual) + target bintang +
/// kecepatan, tersambung. Klik = panel dgn tombol ganti Bintang / Manual
/// di paling atas.
class _ModeControl extends StatelessWidget {
  const _ModeControl();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final plan = s.planRunning;
    final manual = !plan && s.freeManual;
    final segs = s.segments;
    final ai = s.activeSegment;
    final seg = ai != null && ai < segs.length ? segs[ai] : null;
    final angka = t.labelLarge!.copyWith(
        color: c.onSurface, fontFeatures: const [FontFeature.tabularFigures()]);
    final redup = t.labelMedium!.copyWith(color: c.onSurfaceVariant);

    Widget garis() => Container(
          width: 1,
          height: 18,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: c.outlineVariant,
        );

    final (IconData ikon, String nama) = plan
        ? (Icons.lock_rounded, 'Rencana')
        : manual
            ? (Icons.bolt_rounded, 'Manual')
            : (Icons.star_rounded, 'Bintang');

    final g = s.guess;
    final Widget target = plan
        ? (seg == null ? Text('-', style: redup) : _PlanTarget(seg))
        : manual
            ? Row(mainAxisSize: MainAxisSize.min, children: [
                Text(g == null ? '? ' : '≈ ', style: redup),
                Opacity(
                  opacity: 0.75,
                  child: StarRow((g?['stars'] as num?)?.toInt() ?? 0,
                      silver: g?['silver'] == true, size: 13),
                ),
              ])
            : StarRow(s.freeStars, silver: s.freeSilver, size: 13);

    final String laju = manual
        ? '${s.wpm} wpm · ${s.acc}%'
        // platinum santai belum mengetik: kecepatannya baru tahu dari level
        : s.autoWpm >= 400 && s.platinumRelaxed
            ? 'santai'
            : s.autoWpm > 0
                ? '${s.autoWpm} wpm'
                : 'otomatis';

    return Popover(
      alignRight: false,
      width: 340,
      trigger: (_, toggle, open) => Tip(
        message: plan
            ? 'Rencana jalan: target & kecepatan ikut bagian rencana'
            : 'Mode, target bintang & kecepatan',
        child: Material(
          color: open ? c.surfaceContainerHigh : c.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg),
            side: BorderSide(color: open ? c.primary : c.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.lg),
            hoverColor: c.surfaceContainerHigh,
            onTap: toggle,
            child: SizedBox(
              height: 40,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(ikon, size: 15, color: plan ? c.onSurfaceVariant : c.primary),
                  const SizedBox(width: 6),
                  Text(nama, style: t.labelLarge!.copyWith(color: c.onSurface)),
                  garis(),
                  target,
                  garis(),
                  if (!manual) ...[
                    Icon(Icons.speed_rounded, size: 14, color: c.onSurfaceVariant),
                    const SizedBox(width: 5),
                  ],
                  Text(laju, style: manual ? angka : redup),
                  const SizedBox(width: 2),
                  Icon(Icons.expand_more_rounded, size: 18, color: c.onSurfaceVariant),
                ]),
              ),
            ),
          ),
        ),
      ),
      content: (_, close) => const _ModePanel(),
    );
  }
}

/// Isi panel mode: ganti Bintang / Manual di atas, lalu pilihannya.
class _ModePanel extends StatelessWidget {
  const _ModePanel();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final redup = t.bodySmall!.copyWith(color: c.onSurfaceVariant);
    if (s.planRunning) {
      final segs = s.segments;
      final ai = s.activeSegment;
      final seg = ai != null && ai < segs.length ? segs[ai] : null;
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.lock_rounded, size: 16, color: c.onSurfaceVariant),
            const SizedBox(width: 8),
            Text('Rencana sedang jalan', style: t.titleSmall),
          ]),
          const SizedBox(height: 12),
          if (seg != null)
            Row(children: [
              Text('Bagian ${seg.label}', style: t.bodyMedium),
              const Spacer(),
              _PlanTarget(seg),
            ]),
          const SizedBox(height: 8),
          Text('Target & kecepatan ikut bagian rencana. Stop dulu untuk pakai Manual.',
              style: redup),
          if (s.planHasPlatinum) ...[
            const SizedBox(height: 12),
            const _PlatinumPace(),
          ],
        ]),
      );
    }
    final manual = s.freeManual;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: false, label: Text('Bintang'), icon: Icon(Icons.star_rounded, size: 16)),
            ButtonSegment(value: true, label: Text('Manual'), icon: Icon(Icons.bolt_rounded, size: 16)),
          ],
          selected: {manual},
          onSelectionChanged: (v) => s.setFreeMode(v.first),
        ),
      ),
      AnimatedSize(
        duration: Motion.medium,
        curve: Motion.out,
        alignment: Alignment.topCenter,
        child: manual
            ? const SpeedPanel()
            : Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  StarScale.single(
                    value: codeOf(s.freeStars, s.freeSilver),
                    onChanged: (k) => s.setFreeStars(starsOfCode(k), silverOfCode(k)),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Icon(Icons.speed_rounded, size: 14, color: c.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                          s.freeSilver
                              ? (s.platinumRelaxed
                                  ? 'Platinum: tanpa salah, sedikit di atas kecepatan minimalnya.'
                                  : 'Platinum: secepatnya tanpa salah.')
                              : 'Kecepatan naik-turun tiap frasa, rata-ratanya pas untuk bintangnya.',
                          style: redup),
                    ),
                  ]),
                  // pilihan kecepatan platinum cuma muncul kalau target platinum dipilih
                  AnimatedSize(
                    duration: Motion.medium,
                    curve: Motion.out,
                    alignment: Alignment.topCenter,
                    child: s.freeSilver
                        ? const Padding(padding: EdgeInsets.only(top: 12), child: _PlatinumPace())
                        : const SizedBox(width: double.infinity),
                  ),
                ]),
              ),
      ),
    ]);
  }
}

/// Kecepatan target platinum (bebas & rencana): secepatnya / santai.
class _PlatinumPace extends StatelessWidget {
  const _PlatinumPace();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Row(children: [
      Icon(Icons.workspace_premium_rounded, size: 16, color: c.onSurfaceVariant),
      const SizedBox(width: 6),
      Text('Platinum', style: t.labelLarge),
      const Spacer(),
      Tip(
        message: 'Santai: tetap tanpa salah, tapi cuma sedikit di atas kecepatan '
            'minimal platinum level itu, naik-turun tiap frasa.',
        child: SegmentedButton<bool>(
          showSelectedIcon: false,
          style: const ButtonStyle(visualDensity: VisualDensity.compact),
          segments: const [
            ButtonSegment(value: false, label: Text('Secepatnya')),
            ButtonSegment(value: true, label: Text('Santai')),
          ],
          selected: {s.platinumRelaxed},
          onSelectionChanged: (v) => s.setPlatinumRelaxed(v.first),
        ),
      ),
    ]);
  }
}

// ------------------------------------------------------------- banner
class _Banners extends StatelessWidget {
  const _Banners();

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final items = <Widget>[
      if (!s.licensed) const _LicenseBanner(key: ValueKey('lic')),
      for (final a in s.asks) _AskBanner(key: ValueKey(a.id), ask: a),
    ];
    return AnimatedSize(
      duration: Motion.medium,
      curve: Motion.out,
      alignment: Alignment.topCenter,
      child: Column(children: items),
    );
  }
}

class _BannerShell extends StatelessWidget {
  const _BannerShell({required this.icon, required this.text, required this.actions, this.color});
  final IconData icon;
  final String text;
  final List<Widget> actions;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final col = color ?? c.tertiary;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: col.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: col.withValues(alpha: 0.25)),
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: col),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: t.bodyMedium)),
        ...actions,
      ]),
    );
  }
}

class _AskBanner extends StatelessWidget {
  const _AskBanner({super.key, required this.ask});
  final SidecarAsk ask;

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final p = ask.params;
    final (IconData icon, String text, List<(String, Object?, bool)> acts) =
        switch (ask.method) {
      'login.needed' => (
          Icons.login_rounded,
          'Sesi edclub habis. Login dulu di halaman sebelah.',
          [('Akun sekolah', {'kind': 'sekolah'}, false), ('Login', {'kind': 'individu'}, true)]
        ),
      'level.locked' => (
          Icons.lock_outline_rounded,
          'Level ${p['level']} masih terkunci. Lewati ke level berikutnya?',
          [('Berhenti', {'skip': false}, false), ('Lewati', {'skip': true}, true)]
        ),
      'level.next' => (
          Icons.hourglass_bottom_rounded,
          'Level ${p['level']} belum maju 2 menit. Tetap tunggu?',
          [('Berhenti', {'wait': false}, false), ('Tunggu', {'wait': true}, true)]
        ),
      'browser.force_close' => (
          Icons.warning_amber_rounded,
          '${p['name']} perlu ditutup supaya bot bisa jalan.',
          [('Jangan', {'ok': false}, false), ('Tutup', {'ok': true}, true)]
        ),
      _ => (Icons.help_outline_rounded, ask.method, [('Oke', <String, dynamic>{}, true)]),
    };
    void jawab(Object? r) {
      if (ask.method == 'login.needed') s.call('login.open', r as Map<String, dynamic>);
      s.answer(ask, r);
    }

    return _BannerShell(icon: icon, text: text, actions: [
      for (final (label, r, primary) in acts)
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: primary
              ? Press(child: FilledButton(onPressed: () => jawab(r), child: Text(label)))
              : TextButton(onPressed: () => jawab(r), child: Text(label)),
        ),
    ]);
  }
}

class _LicenseBanner extends StatefulWidget {
  const _LicenseBanner({super.key});
  @override
  State<_LicenseBanner> createState() => _LicenseBannerState();
}

class _LicenseBannerState extends State<_LicenseBanner> {
  final _nick = TextEditingController();
  bool _kirim = false;

  @override
  void dispose() {
    _nick.dispose();
    super.dispose();
  }

  Future<void> _go(AppStore s) async {
    setState(() => _kirim = true);
    await s.call('license.request', {'nickname': _nick.text});
    if (mounted) setState(() => _kirim = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    final st = s.license['state'];
    final akun = '${s.license['account'] ?? ''}';
    final nama = akun.isEmpty ? 'ini' : akun;
    if (st == 'pending') {
      return _BannerShell(
        icon: Icons.key_rounded,
        color: c.secondary,
        text: 'Permintaan untuk akun $nama terkirim. Tekan Mulai lagi begitu pemilik menyetujui.',
        actions: const [
          Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        ],
      );
    }
    if (st == 'checking') {
      return _BannerShell(
        icon: Icons.key_rounded,
        color: c.secondary,
        text: 'Memeriksa lisensi...',
        actions: const [
          Padding(
            padding: EdgeInsets.all(10),
            child: SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          ),
        ],
      );
    }
    if (st == 'revoked') {
      return _BannerShell(
        icon: Icons.block_rounded,
        color: c.error,
        text: 'Akses akun $nama dicabut. Hubungi pemilik kalau ini keliru.',
        actions: const [],
      );
    }
    return _BannerShell(
      icon: Icons.key_rounded,
      color: c.secondary,
      text: 'Akun $nama belum aktif. Tulis nama panggilanmu untuk minta izin.',
      actions: [
        SizedBox(
          width: 180,
          child: TextField(
            controller: _nick,
            style: t.bodyMedium,
            onSubmitted: (_) => _go(s),
            decoration: const InputDecoration(hintText: 'Nama panggilan', isDense: true),
          ),
        ),
        const SizedBox(width: 8),
        Press(
          child: FilledButton(
            onPressed: _kirim ? null : () => _go(s),
            child: Text(_kirim ? 'Mengirim...' : 'Kirim'),
          ),
        ),
      ],
    );
  }
}
