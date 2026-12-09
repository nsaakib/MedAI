import '../localization.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../design.dart';
import '../models.dart';
import '../services/retailer_session.dart';
import '../services/cart_queue.dart';
import '../services/cart_timing.dart';

/// A best-effort normal-UI assistant. Never submits an order or payment.
class AroggaCartLive extends StatefulWidget {
  const AroggaCartLive({super.key, required this.rows});
  final List<Map<String, dynamic>> rows;
  @override
  State<AroggaCartLive> createState() => _AroggaCartLiveState();
}

class _AroggaCartLiveState extends State<AroggaCartLive> {
  late final WebViewController controller;
  Future<void>? retailerReady;
  Future<String>? cartScript;
  int lastRenderProgress = -1;
  int generation = 0, index = 0, progress = 0;
  bool running = false, started = false, consent = false, loginRequired = false;
  final confirmed = <int>{};
  final skipped = <int, String>{};
  String profilePhone = '';
  bool useProfilePhone = false, loginSendTried = false;
  String status =
      'Review the supplier page. Start only after checking your selected items.';
  Map<String, dynamic> get row => widget.rows[index];
  Map<String, dynamic> get quote => Map<String, dynamic>.from(row['quote']);

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => progress = 100);
          },
          onProgress: (p) {
            if (!mounted || (p != 100 && (p - lastRenderProgress).abs() < 8))
              return;
            lastRenderProgress = p;
            setState(() => progress = p);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted && !running)
              pause(
                'Supplier page failed to load. Use its controls manually or retry.',
              );
          },
          onNavigationRequest: (r) async {
            final u = Uri.tryParse(r.url);
            if (u?.scheme == 'https' &&
                ['www.arogga.com', 'arogga.com'].contains(u?.host))
              return NavigationDecision.navigate;
            if (!r.isMainFrame) return NavigationDecision.navigate;
            if (running) {
              pause(
                'External navigation needs your review. Automation has stopped.',
              );
              return NavigationDecision.prevent;
            }
            if (u?.scheme == 'https' && mounted) {
              final open = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(tr('Open external page?')),
                  content: Text(
                    tr(
                      'Continue manually at ${u!.host}? Med.ai will not fill payment details or submit an order.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: Text(tr('Stay here')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(tr('Open')),
                    ),
                  ],
                ),
              );
              if (open == true)
                await launchUrl(u!, mode: LaunchMode.externalApplication);
            }
            return NavigationDecision.prevent;
          },
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!started) {
      final digits = Scope.of(
        context,
      ).phone.replaceAll(RegExp(r'[\s()+-]'), '');
      profilePhone = digits.startsWith('880') ? digits.substring(2) : digits;
      if (!RegExp(r'^01[3-9]\d{8}$').hasMatch(profilePhone)) profilePhone = '';
      started = true;
      retailerReady = RetailerSession.prepare(
        Scope.of(context).userId!,
        controller,
      );
      retailerReady!
          .then((_) async {
            if (mounted && !running)
              await controller.loadRequest(Uri.parse(quote['source_url']));
          })
          .catchError((Object e) {
            if (mounted && !running)
              pause(
                'Could not open the supplier session. Close this page and try again.',
              );
          });
    }
  }

  @override
  void dispose() {
    generation++;
    super.dispose();
  }

  void pause(String message) {
    generation++;
    if (mounted)
      setState(() {
        running = false;
        status = message;
      });
  }

  bool active(int epoch) => mounted && generation == epoch;

  Future<bool> waitForLogin(String script, int epoch) async {
    if (!active(epoch)) return false;
    setState(() {
      loginRequired = true;
      status =
          'Complete Arogga sign-in below. The assistant will resume after sign-in.';
    });
    if (useProfilePhone && profilePhone.isNotEmpty && !loginSendTried) {
      loginSendTried = true;
      try {
        for (var attempt = 0; attempt < 6 && active(epoch); attempt++) {
          final result = await controller
              .runJavaScriptReturningResult(
                '(()=>{$script;return medaiSendLogin(${jsonEncode(profilePhone)});})()',
              )
              .timeout(const Duration(seconds: 5));
          if (!active(epoch)) return false;
          if (result.toString().contains('sent')) {
            setState(
              () => status =
                  'Code requested on Arogga. Enter or autofill the SMS code below and confirm login.',
            );
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
      } catch (_) {
        /* Leave the visible sign-in panel usable. */
      }
    }
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    var stable = 0;
    while (active(epoch) && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 850));
      if (!active(epoch)) return false;
      try {
        final raw = await controller
            .runJavaScriptReturningResult(
              '(()=>{$script;medaiPrepareOtp();return medaiLoginRequired() || document.readyState === "loading";})()',
            )
            .timeout(const Duration(seconds: 5));
        stable = raw.toString() == 'false' ? stable + 1 : 0;
        if (stable >= 2 && active(epoch)) {
          setState(() => loginRequired = false);
          return true;
        }
      } catch (_) {
        stable = 0;
      }
    }
    if (active(epoch))
      pause(
        'Sign-in was not completed. Finish it on Arogga, then tap Fill / Resume Cart.',
      );
    return false;
  }

  void skipCurrent(String reason) {
    if (mounted) setState(() => skipped[index] = reason);
  }

  // The WebView loadRequest future acknowledges navigation, not page readiness.
  // Check the actual document in the same evaluation as the existing assistant.
  // Never run a cart action on a stale document or an unexpected origin.
  String guardedCartStep(
    String script,
    Map<String, dynamic> request,
    String token,
    bool allowAction,
  ) =>
      '''(() => {
    const medaiGateResult = (status, message) => JSON.stringify({status, message});
    const medaiGateUrl = new URL(window.location.href);
    if (medaiGateUrl.protocol !== 'https:' ||
        !['www.arogga.com', 'arogga.com'].includes(medaiGateUrl.hostname) ||
        (medaiGateUrl.port && medaiGateUrl.port !== '443')) {
      return medaiGateResult('page_wait', 'Waiting for the supplier product page.');
    }
    if (document.readyState === 'loading' || !document.body) {
      return medaiGateResult('page_wait', 'Waiting for the supplier document to load.');
    }
    const medaiGateToken = medaiGateUrl.searchParams.get('_medai_run');
    const medaiGateMatches = medaiGateToken === ${jsonEncode(token)};
    if (medaiGateToken && !medaiGateMatches) {
      return medaiGateResult('page_wait', 'Waiting for the assigned product; the previous page is still visible.');
    }
    if (medaiGateMatches && !${jsonEncode(allowAction)}) {
      return medaiGateResult('page_ready', 'Product page opened; waiting for its controls to settle.');
    }
    try {
      return (() => {
      $script;
      if (!medaiGateMatches) {
        // Login detection is read-only; a supplier redirect may remove the token.
        // Never invoke the cart mutation helper without the assigned token.
        if (medaiLoginRequired()) {
          return medaiGateResult('login_required', 'Supplier sign-in is required.');
        }
        return medaiGateResult('page_wait', 'Waiting for this product URL and navigation token. The supplier may have redirected or removed the token.');
      }
      return JSON.stringify(medaiCartStep(${jsonEncode(request)}));
      })();
    } catch (e) {
      return medaiGateResult('script_error', 'Supplier assistant JavaScript error: ' + (e && e.name ? e.name : 'UnknownError'));
    }
  })()''';

  Future<void> fill() async {
    if (running || !consent) return;
    final epoch = ++generation;
    final runTime = Stopwatch()..start();
    setState(() {
      index = 0;
      confirmed.clear();
      loginSendTried = false;
      skipped.clear();
      running = true;
      status = 'Verifying product and current price…';
    });
    try {
      await retailerReady?.timeout(const Duration(seconds: 7));
      final script = await (cartScript ??= rootBundle.loadString(
        'assets/arogga_assistant.js',
      ));
      if (!active(epoch)) return;
      // Check the visible login panel once before replacing the current page.
      // Subsequent rows detect sign-in via the exact same JS step that checks the product.
      try {
        final raw = await controller
            .runJavaScriptReturningResult(
              '(()=>{$script;return medaiLoginRequired();})()',
            )
            .timeout(const Duration(milliseconds: 650));
        if (raw.toString() == 'true' && !await waitForLogin(script, epoch))
          return;
      } catch (_) {
        /* The preview may still be loading. */
      }
      if (!active(epoch)) return;
      final finished = await processCartQueue(widget.rows.length, () => active(epoch), (
        item,
      ) async {
        if (!active(epoch)) return false;
        setState(() => index = item);
        final q = quote;
        final packs = row['packs'];
        if (packs is! int || packs <= 0 || packs > 100) {
          skipCurrent('Quantity needs supplier review.');
          return true;
        }
        final expiry = int.tryParse('${q['expires_at']}');
        if (expiry == null ||
            expiry <= DateTime.now().millisecondsSinceEpoch ~/ 1000) {
          skipCurrent(
            'Price estimate is expired or invalid. Refresh the quote.',
          );
          return true;
        }
        final expected = Uri.tryParse('${q['source_url'] ?? ''}');
        if (expected == null ||
            expected.scheme != 'https' ||
            !['www.arogga.com', 'arogga.com'].contains(expected.host) ||
            expected.userInfo.isNotEmpty ||
            expected.port != 443) {
          skipCurrent('Supplier product link could not be verified.');
          return true;
        }
        var loginInterruptions = 0;
        var navigationRetries = 0;
        var completed = false;
        while (active(epoch) && !completed) {
          // A new URL per attempt forces the visible product to re-read
          // supplier state. A late script from a different attempt cannot click.
          final token =
              '${DateTime.now().microsecondsSinceEpoch}-$epoch-$item-$loginInterruptions-$navigationRetries';
          final target = expected.replace(
            queryParameters: {...expected.queryParameters, '_medai_run': token},
          );
          const bridgeWait = Duration(seconds: 7);
          var lastStep = 'Waiting for Arogga to load this product.';
          if (!active(epoch)) return false;
          setState(() {
            progress = 0;
            lastRenderProgress = -1;
            status = 'Opening item ${item + 1} of ${widget.rows.length}…';
          });
          try {
            await controller.loadRequest(target).timeout(bridgeWait);
          } on TimeoutException {
            // The page may still open. Check the assigned URL until the row deadline.
            lastStep = 'Arogga did not acknowledge the page load.';
          } catch (_) {
            if (navigationRetries++ == 0) continue;
            skipCurrent('Could not load the supplier product.');
            break;
          }
          final rowDeadline = DateTime.now().add(const Duration(seconds: 42));
          var interrupted = false;
          final rowTimer = Stopwatch()..start();
          Duration? readySince;
          while (DateTime.now().isBefore(rowDeadline)) {
            var cycleDelay = cartProbeDelay(rowTimer.elapsed);
            if (!active(epoch)) return false;
            try {
              // Allow actions only after the assigned page has been observed
              // ready for a short settling window. Re-check the token inside
              // JavaScript immediately before invoking the existing assistant.
              final allowAction =
                  readySince != null &&
                  rowTimer.elapsed - readySince >=
                      const Duration(milliseconds: 1800);
              final request = <String, dynamic>{
                ...q,
                'target_packs': packs,
                'run_token': token,
                'deadline_ms': DateTime.now()
                    .add(bridgeWait)
                    .millisecondsSinceEpoch,
              };
              dynamic decoded = await controller
                  .runJavaScriptReturningResult(
                    guardedCartStep(script, request, token, allowAction),
                  )
                  .timeout(bridgeWait);
              if (decoded is String) decoded = jsonDecode(decoded);
              if (decoded is String) decoded = jsonDecode(decoded);
              final result = Map<String, dynamic>.from(decoded as Map);
              if (!active(epoch)) return false;
              final outcome = result['status'];
              cycleDelay = cartProbeDelay(
                rowTimer.elapsed,
                justClicked: outcome == 'clicked',
              );
              lastStep =
                  '${result['message'] ?? 'Checking supplier quantity.'}';
              if (outcome == 'page_wait') {
                readySince = null;
              } else if (outcome == 'page_ready') {
                readySince ??= rowTimer.elapsed;
              }
              if (outcome == 'script_error') {
                // Do not retry a possibly partially executed cart action.
                // A read-only login probe may safely be tried again.
                if (allowAction) {
                  skipCurrent(lastStep);
                  completed = true;
                  break;
                }
                readySince = null;
              }
              if (outcome == 'ready') {
                setState(() => confirmed.add(item));
                completed = true;
                break;
              }
              if (outcome == 'login_required') {
                if (++loginInterruptions > 2) {
                  pause(
                    'Arogga sign-in is still required. Complete it before resuming.',
                  );
                  return false;
                }
                if (!await waitForLogin(script, epoch)) return false;
                interrupted = true;
                break;
              }
              if (outcome == 'blocked') {
                skipCurrent('Supplier verification blocked: $lastStep');
                completed = true;
                break;
              }
              if (outcome == 'manual') {
                skipCurrent(lastStep);
                completed = true;
                break;
              }
              final nextStatus =
                  'Item ${item + 1}/${widget.rows.length}: $lastStep';
              if (status != nextStatus) setState(() => status = nextStatus);
            } on TimeoutException {
              lastStep =
                  'The supplier view stopped responding. Quantity was not confirmed.';
              // A timed-out mutation may still be in flight. Do not retry it
              // or assume the item was saved; the user can review the cart.
              break;
            } catch (e) {
              // Navigation can briefly make JavaScript unavailable. Keep an
              // actionable error category without logging prescription data.
              if (!active(epoch)) return false;
              readySince = null;
              lastStep = 'Supplier bridge/result error (${e.runtimeType}).';
              final nextStatus =
                  'Item ${item + 1}/${widget.rows.length}: $lastStep';
              if (status != nextStatus) setState(() => status = nextStatus);
            }
            await Future<void>.delayed(cycleDelay);
          }
          if (!active(epoch)) return false;
          if (interrupted) continue;
          if (!completed) {
            skipCurrent('Timed out. $lastStep');
            completed = true;
          }
        }
        return true;
      });
      if (finished && active(epoch))
        setState(() {
          running = false;
          loginRequired = false;
          status =
              '${confirmed.length}/${widget.rows.length} quantities verified '
              'in ${(runTime.elapsedMilliseconds / 1000).toStringAsFixed(1)}s. '
              '${skipped.isEmpty ? 'Review the supplier cart before checkout.' : '${skipped.length} need review. Open the supplier cart to check what was saved.'}';
        });
    } catch (_) {
      if (active(epoch))
        pause(
          'The supplier session could not be verified. Use the visible Arogga controls or resume.',
        );
    }
  }

  void reviewSkipped() => showDialog<void>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(tr('Items to review on Arogga')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in skipped.entries)
              ListTile(
                title: Text(
                  tr(
                    '${(widget.rows[entry.key]['quote'] as Map)['product_name']}',
                  ),
                ),
                subtitle: Text(tr(entry.value)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: Text(tr('Close'))),
      ],
    ),
  );

  Future<void> openSupplierCart() async {
    try {
      final script = await rootBundle.loadString('assets/arogga_assistant.js');
      if (!mounted || running) return;
      final result = await controller.runJavaScriptReturningResult(
        '(()=>{$script;return medaiOpenSupplierCart();})()',
      );
      if (mounted && !result.toString().contains('opened'))
        pause('Tap the cart icon on the supplier website to review all items.');
    } catch (_) {
      if (mounted) pause('Tap the cart icon on Arogga to continue manually.');
    }
  }

  void showList() => showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('Medicines in this order')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < widget.rows.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  confirmed.contains(i)
                      ? Icons.check_circle
                      : skipped.containsKey(i)
                      ? Icons.error_outline
                      : Icons.radio_button_unchecked,
                  color: confirmed.contains(i)
                      ? mint
                      : skipped.containsKey(i)
                      ? Colors.orange
                      : ink2,
                ),
                title: Text(
                  tr(
                    '${widget.rows[i]['quote']?['product_name'] ?? widget.rows[i]['name'] ?? ''}',
                  ),
                ),
                subtitle: Text(
                  skipped.containsKey(i)
                      ? tr(skipped[i]!)
                      : tr(confirmed.contains(i) ? 'Added' : 'Not added yet'),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('Close'))),
      ],
    ),
  );

  Widget _circle({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onTap,
    double size = 52,
  }) => Tooltip(
    message: tooltip,
    child: Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Material(
        color: Colors.white,
        shape: const CircleBorder(
          side: BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, color: navy, size: size * .5),
          ),
        ),
      ),
    ),
  );

  Widget _check(String text, bool value, ValueChanged<bool> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFCFDBFF), width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onChanged(!value),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 14, 6),
              child: Row(
                children: [
                  Transform.scale(
                    scale: 1.3,
                    child: Checkbox(
                      value: value,
                      onChanged: (v) => onChanged(v ?? false),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        color: navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext c) => PopScope(
    onPopInvokedWithResult: (didPop, result) {
      if (didPop) generation++;
    },
    child: Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                child: Row(
                  children: [
                    _circle(
                      tooltip: tr('Back'),
                      icon: Icons.chevron_left,
                      onTap: () => Navigator.maybePop(c),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        tr('Arogga cart assistant'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: navy,
                        ),
                      ),
                    ),
                    _circle(
                      tooltip: tr('Continue manually in browser'),
                      icon: Icons.open_in_new,
                      onTap: running
                          ? null
                          : () async {
                              final uri = Uri.tryParse(
                                await controller.currentUrl() ??
                                    quote['source_url'],
                              );
                              if (uri != null &&
                                  uri.scheme == 'https' &&
                                  [
                                    'www.arogga.com',
                                    'arogga.com',
                                  ].contains(uri.host)) {
                                await launchUrl(
                                  uri,
                                  mode: LaunchMode.externalApplication,
                                );
                              }
                            },
                    ),
                    const SizedBox(width: 8),
                    _circle(
                      tooltip: tr('Clear supplier login/session'),
                      icon: Icons.logout,
                      onTap: running
                          ? null
                          : () async {
                              await RetailerSession.clear();
                              if (mounted) {
                                setState(
                                  () => status =
                                      'Supplier session cleared. Log in again on Arogga if needed.',
                                );
                                await RetailerSession.prepare(
                                  Scope.of(c).userId!,
                                  controller,
                                );
                                await controller.reload();
                              }
                            },
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: constraints.maxHeight * (loginRequired ? .30 : .42),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
                        decoration: BoxDecoration(
                          gradient: gradient,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr(
                                          'Medicine {value}/{value} · {value} added',
                                        )
                                        .replaceFirst(
                                          '{value}',
                                          digits('${index + 1}'),
                                        )
                                        .replaceFirst(
                                          '{value}',
                                          digits('${widget.rows.length}'),
                                        )
                                        .replaceFirst(
                                          '{value}',
                                          digits('${confirmed.length}'),
                                        ),
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                Material(
                                  color: const Color(0x33FFFFFF),
                                  shape: const StadiumBorder(),
                                  child: InkWell(
                                    customBorder: const StadiumBorder(),
                                    onTap: showList,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 10,
                                      ),
                                      child: Text(
                                        tr('See list'),
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            gap(10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                minHeight: 8,
                                value: widget.rows.isEmpty
                                    ? 0
                                    : confirmed.length / widget.rows.length,
                                backgroundColor: const Color(0x40FFFFFF),
                                color: Colors.white,
                              ),
                            ),
                            gap(10),
                            Text(
                              '${tr('${quote['product_name']} · ${row['packs']} pack(s) · ${money(row['line_total_minor'])}')}\n${tr(status)}',
                              style: const TextStyle(
                                fontSize: 15,
                                height: 1.45,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!running && !loginRequired)
                        _check(
                          tr(
                            'Allow Med.ai to add only these reviewed products and quantities. I will review checkout and pay manually.',
                          ),
                          consent,
                          (v) => setState(() => consent = v),
                        ),
                      if (!running && profilePhone.isNotEmpty)
                        _check(
                          tr(
                            'Use my Med.ai profile number and request an Arogga SMS code',
                          ),
                          useProfilePhone,
                          (v) => setState(() => useProfilePhone = v),
                        ),
                      if (!running && skipped.isNotEmpty)
                        TextButton(
                          onPressed: reviewSkipped,
                          child: Text(
                            tr('Review ${skipped.length} unfinished items'),
                          ),
                        ),
                      gap(12),
                      Row(
                        children: [
                          Expanded(
                            child: ActionButton(
                              tr(
                                running
                                    ? 'Stop Assistant'
                                    : 'Fill / Resume Cart',
                              ),
                              icon: null,
                              onTap: running
                                  ? () => pause(
                                      'Paused. You can use Arogga manually or resume verification.',
                                    )
                                  : consent
                                  ? fill
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          _circle(
                            tooltip: tr('Next product (manual)'),
                            icon: Icons.skip_next_rounded,
                            size: 60,
                            onTap: running || index + 1 >= widget.rows.length
                                ? null
                                : () {
                                    setState(() => index++);
                                    controller.loadRequest(
                                      Uri.parse(quote['source_url']),
                                    );
                                  },
                          ),
                        ],
                      ),
                      if (!running && !loginRequired)
                        TextButton.icon(
                          onPressed: openSupplierCart,
                          icon: const Icon(
                            Icons.shopping_cart_outlined,
                            size: 22,
                          ),
                          label: Text(
                            tr('Open Supplier Cart · checkout manually'),
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Container(height: 1.5, color: border),
              SizedBox(
                height: 4,
                child: progress < 100
                    ? LinearProgressIndicator(value: progress / 100)
                    : null,
              ),
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: WebViewWidget(controller: controller),
                    ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: const ShapeDecoration(
                            color: Color(0xE6283A8C),
                            shape: StadiumBorder(),
                          ),
                          child: Text(
                            tr('Real Arogga page · inside the app'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (MediaQuery.sizeOf(c).height > 600)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    tr(
                      'Confirm the SMS code, prescription and order on Arogga. Payment is always manual.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 13, color: ink2),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
