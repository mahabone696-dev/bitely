import '../data/settings.dart';

/// A purchasable Pro plan. Prices here are PLACEHOLDERS for the mock; real prices must come from the store.
class ProPlan {
  final String id, title, price, period, perMonth;
  final int trialDays;
  final int? savePercent;
  const ProPlan(this.id, this.title, this.price, this.period, this.perMonth, this.trialDays, [this.savePercent]);
}

sealed class PurchaseResult {}

class PurchaseSuccess extends PurchaseResult {
  PurchaseSuccess(this.plan, this.trialEndsMillis);
  final ProPlan plan;
  final int trialEndsMillis;
}

class PurchaseCancelled extends PurchaseResult {}

class PurchaseError extends PurchaseResult {
  PurchaseError(this.message);
  final String message;
}

/// Abstraction over the store. The app only talks to this interface.
///
/// TODO(billing): implement `StoreBillingService` with the `in_app_purchase` plugin
///   (Google Play Billing on Android, StoreKit on iOS):
///   1. Create subscriptions `bitely_pro_monthly` / `bitely_pro_annual` with a 7-day free-trial offer
///      in Play Console and App Store Connect.
///   2. `InAppPurchase.instance.queryProductDetails({...})` → replace the hard-coded [plans].
///   3. [purchase] → `buyNonConsumable(PurchaseParam(...))`; listen to `purchaseStream`; verify the receipt
///      on YOUR server, then `completePurchase`, and only then set Pro.
///   4. [restore] → `restorePurchases()`. Re-check entitlement on app start.
///   Then swap the binding in `billingProvider` (lib/state/providers.dart).
abstract class BillingService {
  List<ProPlan> get plans;
  Future<PurchaseResult> purchase(ProPlan plan);
  Future<bool> restore();
  /// Testing only: drop Pro locally.
  Future<void> cancel();
}

/// MOCK store for development builds. It does NOT charge anyone or contact any store —
/// it just flips a local "Pro" flag so gated features can be built and tested.
class MockBillingService implements BillingService {
  MockBillingService(this._read, this._update);
  final UserSettings Function() _read;
  final Future<void> Function(UserSettings Function(UserSettings)) _update;

  @override
  final plans = const [
    ProPlan('bitely_pro_annual', 'Annual', r'$29.99', 'year', r'$2.50/mo', 7, 50),
    ProPlan('bitely_pro_monthly', 'Monthly', r'$4.99', 'month', r'$4.99/mo', 7),
  ];

  @override
  Future<PurchaseResult> purchase(ProPlan plan) async {
    await Future<void>.delayed(const Duration(milliseconds: 600)); // simulate the store sheet
    final now = DateTime.now().millisecondsSinceEpoch;
    final trialEnds = now + plan.trialDays * 86400000;
    await _update((s) => s.copyWith(isPro: true, proPlan: plan.id, proSinceMillis: now, trialEndsMillis: trialEnds));
    return PurchaseSuccess(plan, trialEnds);
  }

  @override
  Future<bool> restore() async => _read().isPro;

  @override
  Future<void> cancel() => _update((s) => s.copyWith(isPro: false, proPlan: '', proSinceMillis: 0, trialEndsMillis: 0));
}

/// Free-tier limits, kept in one place so gating stays consistent.
class ProLimits {
  static const freeRecipes = 3;
  /// Free users can plan today + the next 2 days.
  static const freePlanDays = 3;
}
