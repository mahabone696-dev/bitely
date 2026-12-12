import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_purchase/in_app_purchase.dart';

import '../data/settings.dart';

/// A purchasable Pro plan. Store builds replace the placeholder price with the store's localised price.
class ProPlan {
  final String id, title, price, period, perMonth;
  final int trialDays;
  final int? savePercent;
  const ProPlan(this.id, this.title, this.price, this.period, this.perMonth, this.trialDays, [this.savePercent]);
  ProPlan withPrice(String p, String perMonthLabel) => ProPlan(id, title, p, period, perMonthLabel, trialDays, savePercent);
}

sealed class PurchaseResult {}

class PurchaseSuccess extends PurchaseResult {
  PurchaseSuccess(this.plan, this.trialEndsMillis);
  final ProPlan plan;
  /// 0 when the store decides the trial (store builds show the store's own trial terms).
  final int trialEndsMillis;
}

class PurchaseCancelled extends PurchaseResult {}

class PurchaseError extends PurchaseResult {
  PurchaseError(this.message);
  final String message;
}

/// Product ids, shared by both stores. Create these subscriptions (each with a 7-day free-trial offer) in Play Console
/// and App Store Connect.
const kProAnnualId = 'bitely_pro_annual';
const kProMonthlyId = 'bitely_pro_monthly';

/// Placeholder plans shown until the store answers (and in mock builds).
const kDefaultPlans = [
  ProPlan(kProAnnualId, 'Annual', r'$29.99', 'year', r'$2.50/mo', 7, 50),
  ProPlan(kProMonthlyId, 'Monthly', r'$4.99', 'month', r'$4.99/mo', 7),
];

/// How long a store confirmation keeps Pro on without hearing from the store again (offline grace). Every app start
/// asks the store to restore purchases, which renews this while the subscription is alive.
const kEntitlementGrace = Duration(days: 7);

/// Which billing implementation runs: `--dart-define=BITELY_BILLING=store|mock`. Default: the real store in release
/// builds, the simulator in debug/profile builds and tests.
const _billingMode = String.fromEnvironment('BITELY_BILLING');
bool get useStoreBilling => _billingMode == 'store' || (_billingMode.isEmpty && kReleaseMode);

/// Abstraction over the store. The app only talks to this interface.
abstract class BillingService {
  List<ProPlan> get plans;
  /// True for the local simulator (UI says "test build, no payment taken").
  bool get isSimulated;
  /// Fetches localised prices. Safe to call repeatedly.
  Future<void> loadPlans();
  Future<PurchaseResult> purchase(ProPlan plan);
  Future<bool> restore();
  /// Simulator: drop Pro locally. Store builds: no-op (subscriptions are cancelled in the store).
  Future<void> cancel();
  void dispose() {}
}

/// MOCK store for development builds. It does NOT charge anyone or contact any store —
/// it just flips a local "Pro" flag so gated features can be built and tested.
class MockBillingService implements BillingService {
  MockBillingService(this._read, this._update);
  final UserSettings Function() _read;
  final Future<void> Function(UserSettings Function(UserSettings)) _update;

  @override
  final plans = kDefaultPlans;

  @override
  bool get isSimulated => true;

  @override
  Future<void> loadPlans() async {}

  @override
  Future<PurchaseResult> purchase(ProPlan plan) async {
    await Future<void>.delayed(const Duration(milliseconds: 600)); // simulate the store sheet
    final now = DateTime.now().millisecondsSinceEpoch;
    final trialEnds = now + plan.trialDays * 86400000;
    await _update((s) => s.copyWith(
        isPro: true, proPlan: plan.id, proSinceMillis: now, trialEndsMillis: trialEnds, proValidUntilMillis: 0));
    return PurchaseSuccess(plan, trialEnds);
  }

  @override
  Future<bool> restore() async => _read().isPro;

  @override
  Future<void> cancel() =>
      _update((s) => s.copyWith(isPro: false, proPlan: '', proSinceMillis: 0, trialEndsMillis: 0, proValidUntilMillis: 0));

  @override
  void dispose() {}
}

/// Decides whether a store-reported purchase should unlock Pro. The default trusts the store's client-side result,
/// which is fine to launch with but can be fooled on rooted devices. For stronger protection, implement this by
/// sending `purchase.verificationData.serverVerificationData` to your backend, validating it with the Google Play
/// Developer API / App Store Server API there, and returning the backend's answer.
abstract class PurchaseVerifier {
  Future<bool> verify(PurchaseDetails purchase);
}

class ClientSideVerifier implements PurchaseVerifier {
  const ClientSideVerifier();
  @override
  Future<bool> verify(PurchaseDetails purchase) async =>
      {kProAnnualId, kProMonthlyId}.contains(purchase.productID) && purchase.verificationData.serverVerificationData.isNotEmpty;
}

/// Real subscriptions through `in_app_purchase` (Google Play Billing on Android, StoreKit on iOS).
///
/// Flow: [start] listens to the purchase stream and asks the store to restore purchases, so an active subscription
/// re-confirms itself on every launch. Each verified purchased/restored event sets Pro and pushes
/// `proValidUntilMillis` forward by [kEntitlementGrace]; without confirmations Pro lapses after that (cancelled or
/// refunded subscriptions stop being restored). Every purchase is acknowledged with `completePurchase`, otherwise
/// Google refunds it after three days.
class StoreBillingService implements BillingService {
  StoreBillingService(this._read, this._update, {InAppPurchase? iap, this.verifier = const ClientSideVerifier()})
      : _iapOverride = iap;
  final UserSettings Function() _read;
  final Future<void> Function(UserSettings Function(UserSettings)) _update;
  final InAppPurchase? _iapOverride;
  final PurchaseVerifier verifier;

  InAppPurchase get _iap => _iapOverride ?? InAppPurchase.instance;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  final _details = <String, ProductDetails>{};
  final _pending = <String, Completer<PurchaseResult>>{};
  var _restoreFound = false;
  List<ProPlan> _plans = kDefaultPlans;

  @override
  List<ProPlan> get plans => _plans;

  @override
  bool get isSimulated => false;

  /// Call once at start-up.
  Future<void> start() async {
    _sub ??= _iap.purchaseStream.listen(_onPurchases, onError: (Object _) {});
    if (!await _iap.isAvailable()) return;
    unawaited(loadPlans());
    try {
      await _iap.restorePurchases();
    } catch (_) {}
  }

  @override
  Future<void> loadPlans() async {
    try {
      if (!await _iap.isAvailable()) return;
      final r = await _iap.queryProductDetails({kProAnnualId, kProMonthlyId});
      for (final d in r.productDetails) {
        _details[d.id] = d;
      }
      _plans = [
        for (final p in kDefaultPlans)
          if (_details[p.id] case final d?)
            p.withPrice(d.price, p.id == kProAnnualId ? '${d.currencySymbol}${(d.rawPrice / 12).toStringAsFixed(2)}/mo' : '${d.price}/mo')
          else
            p,
      ];
    } catch (_) {
      // Keep the placeholders; purchase() reports the store problem.
    }
  }

  @override
  Future<PurchaseResult> purchase(ProPlan plan) async {
    if (!await _iap.isAvailable()) return PurchaseError('The store is not available. Check that you are signed in to Google Play / the App Store.');
    if (!_details.containsKey(plan.id)) await loadPlans();
    final d = _details[plan.id];
    if (d == null) return PurchaseError('This plan is not available in your store yet. Please try again later.');
    final c = _pending[plan.id] = Completer<PurchaseResult>();
    try {
      final started = await _iap.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: d));
      if (!started) {
        _pending.remove(plan.id);
        return PurchaseError('The purchase could not be started.');
      }
    } catch (e) {
      _pending.remove(plan.id);
      return PurchaseError('The purchase could not be started: $e');
    }
    return c.future.timeout(const Duration(minutes: 5), onTimeout: () {
      _pending.remove(plan.id);
      return PurchaseError('The purchase is still pending. Pro unlocks automatically once the store confirms it.');
    });
  }

  @override
  Future<bool> restore() async {
    if (!await _iap.isAvailable()) return _read().proActiveAt(DateTime.now().millisecondsSinceEpoch);
    _restoreFound = false;
    try {
      await _iap.restorePurchases();
    } catch (_) {}
    // Restored purchases arrive on the purchase stream; give them a moment.
    await Future<void>.delayed(const Duration(seconds: 3));
    return _restoreFound || _read().proActiveAt(DateTime.now().millisecondsSinceEpoch);
  }

  @override
  Future<void> cancel() async {}

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      final plan = kDefaultPlans.where((x) => x.id == p.productID).firstOrNull;
      switch (p.status) {
        case PurchaseStatus.pending:
          break;
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          final ok = plan != null && await verifier.verify(p);
          if (ok) {
            final now = DateTime.now().millisecondsSinceEpoch;
            _restoreFound = true;
            await _update((s) => s.copyWith(
                isPro: true,
                proPlan: p.productID,
                proSinceMillis: s.proSinceMillis == 0 ? now : s.proSinceMillis,
                trialEndsMillis: 0,
                proValidUntilMillis: now + kEntitlementGrace.inMilliseconds));
            _pending.remove(p.productID)?.complete(PurchaseSuccess(plan, 0));
          } else {
            _pending.remove(p.productID)?.complete(PurchaseError('The purchase could not be verified.'));
          }
        case PurchaseStatus.error:
          _pending.remove(p.productID)?.complete(PurchaseError(p.error?.message ?? 'The purchase failed.'));
        case PurchaseStatus.canceled:
          _pending.remove(p.productID)?.complete(PurchaseCancelled());
      }
      if (p.pendingCompletePurchase) {
        try {
          await _iap.completePurchase(p);
        } catch (_) {}
      }
    }
  }

  @override
  void dispose() => _sub?.cancel();
}

/// Free-tier limits, kept in one place so gating stays consistent.
class ProLimits {
  static const freeRecipes = 3;
  /// Free users can plan today + the next 2 days.
  static const freePlanDays = 3;
}
