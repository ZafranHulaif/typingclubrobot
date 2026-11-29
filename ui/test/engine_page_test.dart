// N2: API halaman ala Playwright di atas CDP, diuji dgn bridge palsu.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:typingbot/src/engine/clock.dart';
import 'package:typingbot/src/engine/page.dart';

import 'support/fake_bridge.dart';

Map<String, dynamic> _tree(String url, [List<Map<String, dynamic>> kids = const []]) => {
      'frameTree': {
        'frame': {'id': 'MAIN', 'url': url, 'name': ''},
        'childFrames': kids,
      }
    };

Future<(FakeBridge, Page, FakeClock)> _page({String url = 'https://www.edclub.com/student/course/3'}) async {
  final b = FakeBridge();
  final clock = FakeClock();
  b.handlers['Page.getFrameTree'] = (p, s) => s.isEmpty
      ? _tree(url)
      : {
          'frameTree': {
            'frame': {'id': 'OOP1', 'url': 'https://phaser01balloonvalley.edclub.app/', 'name': 'g', 'parentId': 'MAIN'}
          }
        };
  final page = Page(b, clock: clock);
  await page.attach();
  return (b, page, clock);
}

void main() {
  group('ekspresi evaluate (semantik Playwright)', () {
    test('string fungsi dipanggil, argumen JSON', () {
      expect(Page.buildExpression('() => location.href', null, false),
          '(() => location.href)()');
      expect(Page.buildExpression('(n) => n + 1', 5, true), '((n) => n + 1)(5)');
      expect(Page.buildExpression('async () => { return 1; }', null, false),
          '(async () => { return 1; })()');
      expect(Page.buildExpression('(arg) => {x}', {'a': 'b'}, true),
          '((arg) => {x})({"a":"b"})');
      expect(Page.buildExpression('function () { return 2 }', null, false),
          '(function () { return 2 })()');
    });
    test('selain fungsi = ekspresi apa adanya', () {
      expect(Page.buildExpression('1', null, false), '1');
      expect(Page.buildExpression(' document.title ', 3, true), 'document.title');
    });
  });

  group('attach & frame', () {
    test('aktifkan domain, baca pohon frame, url utama', () async {
      final (b, page, _) = await _page();
      expect(b.named('Page.enable'), isNotEmpty);
      expect(b.named('Runtime.enable'), isNotEmpty);
      expect(b.named('Target.setAutoAttach').first.params['flatten'], isTrue);
      expect(page.url, 'https://www.edclub.com/student/course/3');
      expect(page.mainFrame.isMain, isTrue);
      expect(page.frames.single, page.mainFrame);
    });

    test('url ikut navigasi & SPA', () async {
      final (b, page, _) = await _page();
      b.emit('Page.frameNavigated', {
        'frame': {'id': 'MAIN', 'url': 'https://www.edclub.com/signin'}
      });
      expect(page.url, 'https://www.edclub.com/signin');
      b.emit('Page.navigatedWithinDocument',
          {'frameId': 'MAIN', 'url': 'https://www.edclub.com/student/course/3/lesson/116'});
      expect(page.url, endsWith('/lesson/116'));
    });

    test('iframe satu proses dievaluasi lewat contextId', () async {
      final (b, page, _) = await _page();
      b.emit('Page.frameAttached', {'frameId': 'F2', 'parentFrameId': 'MAIN'});
      b.emit('Page.frameNavigated', {
        'frame': {'id': 'F2', 'parentId': 'MAIN', 'url': 'https://www.edclub.com/x'}
      });
      b.emit('Runtime.executionContextCreated', {
        'context': {'id': 7, 'auxData': {'frameId': 'F2', 'isDefault': true}}
      });
      b.emit('Runtime.executionContextCreated', {
        'context': {'id': 8, 'auxData': {'frameId': 'F2', 'isDefault': false}}
      });
      b.handlers['Runtime.evaluate'] = (p, s) => {
            'result': {'type': 'number', 'value': p['contextId']}
          };
      final f = page.frames.firstWhere((f) => !f.isMain);
      expect(f.url, 'https://www.edclub.com/x');
      expect(await f.evaluate('() => 1'), 7);
      // konteks hancur -> frame tak bisa dievaluasi lagi
      b.emit('Runtime.executionContextDestroyed', {'executionContextId': 7});
      expect(page.frames.length, 1);
    });

    test('iframe lintas origin = sesi anak (Target.attachedToTarget)', () async {
      final (b, page, _) = await _page();
      b.emit('Target.attachedToTarget', {
        'sessionId': 'S1',
        'targetInfo': {'targetId': 'OOP1', 'type': 'iframe', 'url': 'https://phaser01balloonvalley.edclub.app/'},
      });
      await pumpEventQueue();
      expect(b.sent.where((c) => c.session == 'S1').map((c) => c.method),
          containsAll(['Page.enable', 'Runtime.enable', 'Runtime.runIfWaitingForDebugger']));
      b.handlers['Runtime.evaluate'] = (p, s) => {
            'result': {'type': 'string', 'value': 'dari $s ${p['contextId']}'}
          };
      final g = page.frames.firstWhere((f) => !f.isMain);
      expect(g.url, contains('balloonvalley'));
      expect(await g.evaluate('() => 1'), 'dari S1 null');
      b.emit('Target.detachedFromTarget', {'sessionId': 'S1'});
      expect(page.frames.length, 1);
    });
  });

  group('sambung ulang ke sesi CDP yang sudah aktif (Mulai ke-2)', () {
    // tiruan Chromium: Runtime.enable / setAutoAttach yang sudah aktif
    // = no-op (tidak mengumumkan ulang konteks / target yang sudah ada)
    FakeBridge chromium() {
      final b = FakeBridge();
      var runtimeOn = false;
      var autoOn = false;
      var sesi = 0;
      b.handlers['Page.getFrameTree'] = (p, s) => s.isEmpty
          ? _tree('https://www.edclub.com/student/course/3/lesson/405', [
              {
                'frame': {'id': 'F2', 'parentId': 'MAIN', 'url': 'https://www.edclub.com/sportal/program-3/405.play'}
              }
            ])
          : {
              'frameTree': {
                'frame': {'id': 'OOP1', 'url': 'https://phaser01balloonvalley.edclub.app/', 'parentId': 'MAIN'}
              }
            };
      b.handlers['Runtime.disable'] = (p, s) {
        if (s.isEmpty) runtimeOn = false;
        return {};
      };
      b.handlers['Runtime.enable'] = (p, s) {
        if (s.isNotEmpty || runtimeOn) return {};
        runtimeOn = true;
        b.emit('Runtime.executionContextCreated', {
          'context': {'id': 1, 'auxData': {'frameId': 'MAIN', 'isDefault': true}}
        });
        b.emit('Runtime.executionContextCreated', {
          'context': {'id': 7, 'auxData': {'frameId': 'F2', 'isDefault': true}}
        });
        return {};
      };
      b.handlers['Target.setAutoAttach'] = (p, s) {
        if (s.isNotEmpty) return {};
        final on = p['autoAttach'] == true;
        if (on == autoOn) return {};
        autoOn = on;
        if (on) {
          sesi++;
          b.emit('Target.attachedToTarget', {
            'sessionId': 'S$sesi',
            'targetInfo': {'targetId': 'OOP1', 'type': 'iframe', 'url': 'https://phaser01balloonvalley.edclub.app/'},
          });
        } else if (sesi > 0) {
          b.emit('Target.detachedFromTarget', {'sessionId': 'S$sesi'});
        }
        return {};
      };
      return b;
    }

    test('Page baru tetap melihat iframe lesson & iframe game yang sudah ada', () async {
      final b = chromium();
      final p1 = Page(b, clock: FakeClock());
      await p1.attach();
      await pumpEventQueue();
      expect(p1.frames.map((f) => f.id), containsAll(['MAIN', 'F2', 'OOP1']));
      await p1.detach();

      // Mulai ke-2: Page baru di sesi CDP yang sama, tanpa navigasi
      final p2 = Page(b, clock: FakeClock());
      await p2.attach();
      await pumpEventQueue();
      expect(p2.frames.map((f) => f.id), containsAll(['MAIN', 'F2', 'OOP1']));
      b.handlers['Runtime.evaluate'] = (p, s) => {
            'result': {'type': 'string', 'value': '$s/${p['contextId']}'}
          };
      expect(await p2.frames.firstWhere((f) => f.id == 'F2').evaluate('() => 1'), '/7');
      expect(await p2.frames.firstWhere((f) => f.id == 'OOP1').evaluate('() => 1'), 'S2/null');
    });

    test('fokus diemulasikan di halaman utama & sesi anak (seperti Playwright)', () async {
      final b = chromium();
      final page = Page(b, clock: FakeClock());
      await page.attach();
      await pumpEventQueue();
      final calls = b.named('Emulation.setFocusEmulationEnabled').toList();
      expect(calls.map((c) => c.session), containsAll(['', 'S1']));
      expect(calls.every((c) => c.params['enabled'] == true), isTrue);
    });

    test('resync menemukan iframe yang terlewat', () async {
      final b = chromium();
      final page = Page(b, clock: FakeClock());
      await page.attach();
      await pumpEventQueue();
      b.emit('Runtime.executionContextsCleared', {});
      b.emit('Target.detachedFromTarget', {'sessionId': 'S1'});
      expect(page.frames.length, 1);
      await page.resync();
      await pumpEventQueue();
      expect(page.frames.map((f) => f.id), containsAll(['MAIN', 'F2', 'OOP1']));
    });
  });

  group('evaluate', () {
    test('nilai, undefined, error JS', () async {
      final (b, page, _) = await _page();
      var mode = 0;
      b.handlers['Runtime.evaluate'] = (p, s) => switch (mode) {
            0 => {'result': {'type': 'object', 'value': {'a': 1}}},
            1 => {'result': {'type': 'undefined'}},
            _ => {
                'result': {'type': 'object'},
                'exceptionDetails': {'text': 'Uncaught', 'exception': {'description': 'ReferenceError: x'}}
              },
          };
      expect(await page.evaluate('() => ({a: 1})'), {'a': 1});
      final call = b.named('Runtime.evaluate').last.params;
      expect(call['returnByValue'], isTrue);
      expect(call['awaitPromise'], isTrue);
      expect(call.containsKey('contextId'), isFalse);
      mode = 1;
      expect(await page.evaluate('() => undefined'), isNull);
      mode = 2;
      expect(() => page.evaluate('() => x'), throwsA(isA<EvalError>()));
    });

    test('renderer menggantung = alive false (batas waktu)', () async {
      final (b, page, _) = await _page();
      b.handlers['Runtime.evaluate'] = (p, s) => Completer<Map<String, dynamic>>().future;
      expect(await page.alive(timeout: 0.05), isFalse);
      b.handlers['Runtime.evaluate'] = (p, s) => {'result': {'type': 'number', 'value': 1}};
      expect(await page.alive(), isTrue);
    });
  });

  group('keyboard (event sama dgn Playwright)', () {
    test('type huruf, kapital, spasi, Enter', () async {
      final (b, page, clock) = await _page();
      await page.keyboard.type('aA \n', delayMs: 30);
      final ev = b.named('Input.dispatchKeyEvent').map((c) => c.params).toList();
      expect(ev.length, 8);
      expect(ev[0], containsPair('type', 'keyDown'));
      expect(ev[0], containsPair('key', 'a'));
      expect(ev[0], containsPair('code', 'KeyA'));
      expect(ev[0], containsPair('windowsVirtualKeyCode', 65));
      expect(ev[0], containsPair('text', 'a'));
      expect(ev[1], containsPair('type', 'keyUp'));
      expect(ev[2], containsPair('key', 'A'));
      expect(ev[2], containsPair('text', 'A'));
      expect(ev[2], containsPair('modifiers', 0));
      expect(ev[4], containsPair('code', 'Space'));
      expect(ev[4], containsPair('text', ' '));
      expect(ev[6], containsPair('key', 'Enter'));
      expect(ev[6], containsPair('text', '\r'));
      // jeda di antara down & up tiap tombol (keyboard.type delay)
      expect(clock.sleeps, [0.03, 0.03, 0.03, 0.03]);
    });

    test('inputHold: tombol & klik ditahan selama UI app dipakai', () async {
      final (b, page, clock) = await _page();
      var tahan = 5; // 5x cek pertama: UI masih dipakai
      page.inputHold = () => tahan-- > 0;
      await page.keyboard.type('ab');
      final ev = b.named('Input.dispatchKeyEvent').toList();
      expect(ev.length, 4);
      // ditunggu 5x 0.1 dtk sebelum tombol pertama, sesudahnya lancar
      expect(clock.sleeps.take(5), everyElement(0.1));
      tahan = 3;
      await page.mouse.click(10, 20);
      expect(b.named('Input.dispatchMouseEvent').length, 3);
      expect(clock.sleeps.length, 8);
    });

    test('Tab/Backspace tanpa teks = rawKeyDown', () async {
      final (b, page, _) = await _page();
      await page.keyboard.press('Tab');
      await page.keyboard.press('Backspace');
      final ev = b.named('Input.dispatchKeyEvent').map((c) => c.params).toList();
      expect(ev[0]['type'], 'rawKeyDown');
      expect(ev[0]['windowsVirtualKeyCode'], 9);
      expect(ev[2]['type'], 'rawKeyDown');
      expect(ev[2]['windowsVirtualKeyCode'], 8);
    });

    test('Shift ditahan -> huruf jadi kapital, modifier 8; lepas = bersih', () async {
      final (b, page, _) = await _page();
      await page.keyboard.down('Shift');
      await page.keyboard.type('f');
      await page.keyboard.up('Shift');
      final ev = b.named('Input.dispatchKeyEvent').map((c) => c.params).toList();
      expect(ev[0], containsPair('key', 'Shift'));
      expect(ev[0], containsPair('code', 'ShiftLeft'));
      expect(ev[1], containsPair('key', 'F'));
      expect(ev[1], containsPair('modifiers', 8));
      expect(ev.last, containsPair('modifiers', 0));
      expect(page.keyboard.modifiers, 0);
    });

    test('tahan tombol yang sama 2x = autoRepeat', () async {
      final (b, page, _) = await _page();
      await page.keyboard.down('j');
      await page.keyboard.down('j');
      final ev = b.named('Input.dispatchKeyEvent').map((c) => c.params).toList();
      expect(ev[0]['autoRepeat'], isFalse);
      expect(ev[1]['autoRepeat'], isTrue);
    });

    test('karakter di luar layout lewat insertText', () async {
      final (b, page, _) = await _page();
      await page.keyboard.type('é');
      expect(b.named('Input.insertText').single.params['text'], 'é');
    });
  });

  test('mouse.click = moved, pressed, released', () async {
    final (b, page, _) = await _page();
    await page.mouse.click(10, 20);
    final ev = b.named('Input.dispatchMouseEvent').map((c) => c.params['type']).toList();
    expect(ev, ['mouseMoved', 'mousePressed', 'mouseReleased']);
    expect(b.named('Input.dispatchMouseEvent').elementAt(1).params,
        allOf(containsPair('x', 10), containsPair('button', 'left'), containsPair('clickCount', 1)));
  });

  group('iframe sesudah navigasi penuh', () {
    test('goto & reload membaca ulang frame (pengumuman iframe baru tak sampai)', () async {
      final (b, page, _) = await _page();
      var adaIframe = false;
      var sesi = 0;
      b.handlers['Page.navigate'] = (p, s) {
        adaIframe = true; // dokumen baru punya iframe lesson, TANPA event
        scheduleMicrotask(() => b.emit('Page.loadEventFired', {'timestamp': 1}));
        return {'frameId': 'MAIN', 'loaderId': 'L1'};
      };
      b.handlers['Page.reload'] = (p, s) {
        scheduleMicrotask(() => b.emit('Page.loadEventFired', {'timestamp': 2}));
        return {};
      };
      b.handlers['Target.setAutoAttach'] = (p, s) {
        if (s.isEmpty && p['autoAttach'] == true && adaIframe) {
          b.emit('Target.attachedToTarget', {
            'sessionId': 'N${++sesi}',
            'targetInfo': {'targetId': 'OOP1', 'type': 'iframe', 'url': 'https://coreclassictyping.edclub.app/'},
          });
        }
        return {};
      };
      expect(page.frames.length, 1);
      await page.goto('https://www.edclub.com/student/course/3/lesson/127');
      await pumpEventQueue();
      expect(page.frames.map((f) => f.id), ['MAIN', 'OOP1']);
      await page.reload();
      await pumpEventQueue();
      // sesi lama (N1) utk target yang sama dibuang walau detach tak datang
      expect(page.frames.map((f) => f.id), ['MAIN', 'OOP1']);
      b.handlers['Runtime.evaluate'] = (p, s) => {
            'result': {'type': 'string', 'value': 'dari $s'}
          };
      expect(await page.frames.last.evaluate('() => 1'), 'dari N2');
    });
  });

  group('navigasi', () {
    test('goto menunggu load; SPA langsung; error dilempar', () async {
      final (b, page, _) = await _page();
      b.handlers['Page.navigate'] = (p, s) {
        if ('${p['url']}'.contains('bad')) return {'errorText': 'net::ERR_NAME_NOT_RESOLVED'};
        if ('${p['url']}'.contains('spa')) return {'frameId': 'MAIN'};
        scheduleMicrotask(() => b.emit('Page.loadEventFired', {'timestamp': 1}));
        return {'frameId': 'MAIN', 'loaderId': 'L1'};
      };
      await page.goto('https://www.edclub.com/a');
      await page.goto('https://www.edclub.com/spa');
      expect(page.url, 'https://www.edclub.com/spa');
      expect(() => page.goto('https://bad'), throwsA(isA<PageError>()));
    });

    test('goto tanpa load = timeout', () async {
      final (b, page, _) = await _page();
      b.handlers['Page.navigate'] = (p, s) => {'frameId': 'MAIN', 'loaderId': 'L1'};
      expect(() => page.goto('https://www.edclub.com/a', timeout: 0.05),
          throwsA(isA<TimeoutException>()));
    });

    test('goBack lewat riwayat', () async {
      final (b, page, _) = await _page();
      b.handlers['Page.getNavigationHistory'] = (p, s) => {
            'currentIndex': 1,
            'entries': [
              {'id': 11, 'url': 'a'},
              {'id': 12, 'url': 'b'}
            ]
          };
      b.handlers['Page.navigateToHistoryEntry'] = (p, s) {
        scheduleMicrotask(() => b.emit('Page.frameNavigated', {
              'frame': {'id': 'MAIN', 'url': 'a'}
            }));
        return {};
      };
      await page.goBack();
      expect(b.named('Page.navigateToHistoryEntry').single.params['entryId'], 11);
      expect(page.url, 'a');
    });
  });

  group('locator', () {
    test('click = klik mouse di tengah elemen + offset iframe', () async {
      final (b, page, _) = await _page();
      b.emit('Page.frameAttached', {'frameId': 'F2', 'parentFrameId': 'MAIN'});
      b.emit('Page.frameNavigated', {
        'frame': {'id': 'F2', 'parentId': 'MAIN', 'url': 'https://www.edclub.com/v'}
      });
      b.emit('Runtime.executionContextCreated', {
        'context': {'id': 5, 'auxData': {'frameId': 'F2', 'isDefault': true}}
      });
      b.handlers['Runtime.evaluate'] = (p, s) => {
            'result': {'type': 'object', 'value': {'x': 50, 'y': 40}}
          };
      b.handlers['DOM.getFrameOwner'] = (p, s) => {'backendNodeId': 99};
      b.handlers['DOM.getBoxModel'] = (p, s) => {
            'model': {'content': [100, 200, 300, 200, 300, 400, 100, 400]}
          };
      final f = page.frames.firstWhere((f) => !f.isMain);
      await f.locator('.vjs-big-play-button').first.click(timeout: 2);
      final press = b.named('Input.dispatchMouseEvent').elementAt(1).params;
      expect(press['x'], 150);
      expect(press['y'], 240);
      // argumen langkah locator terkirim ke JS
      final expr = '${b.named('Runtime.evaluate').first.params['expression']}';
      expect(expr, contains('.vjs-big-play-button'));
      expect(expr, contains('"i":0'));
    });

    test('click menunggu elemen tampil, lalu timeout', () async {
      final (b, page, _) = await _page();
      b.handlers['Runtime.evaluate'] = (p, s) => {'result': {'type': 'object', 'value': null}};
      expect(() => page.locator('.navbar-continue').first.click(timeout: 0.5),
          throwsA(isA<TimeoutException>()));
    });

    test('count / isVisible / has_text dikirim ke JS', () async {
      final (b, page, _) = await _page();
      b.handlers['Runtime.evaluate'] = (p, s) {
        final e = '${p['expression']}';
        if (e.contains('return els.length')) return {'result': {'type': 'number', 'value': 2}};
        return {'result': {'type': 'boolean', 'value': true}};
      };
      final loc = page.locator('[role="dialog"]').first.locator('button', hasText: 'Confirm');
      expect(await loc.count(), 2);
      expect(await loc.first.isVisible(), isTrue);
      final expr = '${b.named('Runtime.evaluate').first.params['expression']}';
      expect(expr, contains('"t":"Confirm"'));
    });

    test('fill = fokus lalu insertText', () async {
      final (b, page, _) = await _page();
      b.handlers['Runtime.evaluate'] = (p, s) => {'result': {'type': 'boolean', 'value': true}};
      await page.locator('input[name="year"]').fill('2000', timeout: 1);
      expect(b.named('Input.insertText').single.params['text'], '2000');
    });
  });

  test('waitForSelector polling sampai tampil', () async {
    final (b, page, clock) = await _page();
    var n = 0;
    b.handlers['Runtime.evaluate'] = (p, s) => {
          'result': {'type': 'boolean', 'value': ++n >= 3}
        };
    await page.waitForSelector("a[aria-label^='Lesson ']", timeout: 5);
    expect(n, 3);
    expect(clock.sleeps.length, 2);
  });
}
