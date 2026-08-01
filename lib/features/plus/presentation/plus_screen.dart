import 'package:flutter/material.dart';
import 'package:ortam_app/core/backend/backend_mode.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/plus/data/local_plus_store.dart';
import 'package:ortam_app/features/plus/data/plus_purchase_service.dart';
import 'package:ortam_app/features/plus/domain/plus_entitlement.dart';
import 'package:ortam_app/features/taste/presentation/taste_matching_panel.dart';
import 'package:url_launcher/url_launcher.dart';

class PlusScreen extends StatefulWidget {
  const PlusScreen({super.key});

  @override
  State<PlusScreen> createState() => _PlusScreenState();
}

class _PlusScreenState extends State<PlusScreen> {
  PlusBillingPeriod _selectedPeriod = PlusBillingPeriod.yearly;
  PlusEntitlement _entitlement = PlusEntitlement.inactive;
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isLive = false;
  PlusPurchaseService? _purchaseService;
  PlusStoreCatalog _catalog = const PlusStoreCatalog(available: false);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final live = await BackendMode.isLive();
    final entitlement = await LocalPlusStore.load();
    if (!mounted) return;
    setState(() {
      _isLive = live;
      _entitlement = entitlement;
      _selectedPeriod =
          entitlement.isActive ? entitlement.period : PlusBillingPeriod.yearly;
      _isLoading = false;
    });
    if (live) await _loadStore();
  }

  Future<void> _loadStore() async {
    final service = _purchaseService ??= PlusPurchaseService(
      onVerified: _load,
      onError: _message,
      onPending: (pending) {
        if (mounted) setState(() => _isBusy = pending);
      },
    );
    try {
      final catalog = await service.initialize();
      if (mounted) setState(() => _catalog = catalog);
    } catch (error) {
      _message('Google Play ürünleri yüklenemedi: $error');
    }
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _activatePreview() async {
    if (_isBusy) return;
    if (_isLive) {
      try {
        setState(() => _isBusy = true);
        await _purchaseService?.buy(_selectedPeriod);
      } catch (error) {
        _message('$error');
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Plus test erişimi'),
            content: const Text(
              'Chrome geliştirme sürümünde gerçek ücret alınmaz. Bu işlem yalnızca Plus ekranlarını ve yetkilerini test etmek için cihazda geçici bir test hakkı oluşturur. Android mağaza ürünleri bağlandığında aynı akış Google Play satın alma doğrulamasına geçecek.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Test Plus’ı etkinleştir'),
              ),
            ],
          ),
        ) ??
        false;
    if (!mounted || !confirmed) return;
    setState(() => _isBusy = true);
    final entitlement = await LocalPlusStore.activatePreview(_selectedPeriod);
    if (!mounted) return;
    setState(() {
      _entitlement = entitlement;
      _isBusy = false;
    });
  }

  Future<void> _restore() async {
    if (_isLive) {
      setState(() => _isBusy = true);
      try {
        await _purchaseService?.restore();
        _message('Google Play satın alımları kontrol ediliyor.');
      } catch (error) {
        _message('Satın alımlar geri yüklenemedi: $error');
      } finally {
        if (mounted) setState(() => _isBusy = false);
      }
      return;
    }
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _entitlement.isActive
              ? 'Bu cihazdaki Plus hakkın geri yüklendi.'
              : 'Bu test cihazında geri yüklenecek Plus hakkı bulunamadı.',
        ),
      ),
    );
  }

  Future<void> _manageSubscription() async {
    final uri = Uri.parse(
      'https://play.google.com/store/account/subscriptions'
      '?package=com.ortam.app',
    );
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _message('Google Play abonelik yönetimi açılamadı.');
    }
  }

  @override
  void dispose() {
    _purchaseService?.dispose();
    super.dispose();
  }

  String _formatExpiry() {
    final epoch = _entitlement.expiresAtEpoch;
    if (epoch == null) return '';
    final date = DateTime.fromMillisecondsSinceEpoch(epoch);
    return '${date.day.toString().padLeft(2, '0')}.${date.month.toString().padLeft(2, '0')}.${date.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('ORTAM Plus'),
      ),
      body: SafeArea(
        top: false,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          OrtamColors.warning.withValues(alpha: 0.20),
                          OrtamColors.uni.withValues(alpha: 0.12),
                          OrtamColors.surface,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: OrtamColors.warning.withValues(alpha: 0.50),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(
                              Icons.workspace_premium_rounded,
                              color: OrtamColors.warning,
                              size: 42,
                            ),
                            SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Benzer zevklerle daha anlamlı eşleşmeler',
                                style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_entitlement.isActive) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: OrtamColors.brand.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color:
                                    OrtamColors.brand.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  color: OrtamColors.brand,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Plus hakkın aktif • ${_formatExpiry()} tarihine kadar',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  TasteMatchingPanel(
                    entitlement: _entitlement,
                    onRequestPlus: _activatePreview,
                  ),
                  const SizedBox(height: 12),
                  const _FeatureTile(
                    icon: Icons.visibility_rounded,
                    title: 'Öncelikli görünürlük',
                    body:
                        'Tekli, Duo ve açık planlarda uygun kullanıcılara daha önce gösteril.',
                  ),
                  const _FeatureTile(
                    icon: Icons.tune_rounded,
                    title: 'Gelişmiş filtreler',
                    body:
                        'Amaç, semt, mesafe ve doğrulama filtrelerini daha ayrıntılı yönet.',
                  ),
                  const _FeatureTile(
                    icon: Icons.history_toggle_off_rounded,
                    title: 'Daha uzun eşleşme süresi',
                    body:
                        'Aktif eşleşme ve plan davetlerinin daha uzun süre açık kalmasını sağla.',
                  ),
                  const _FeatureTile(
                    icon: Icons.block_rounded,
                    title: 'Reklamsız deneyim',
                    body:
                        'Sponsorlu kartlar açıkça işaretlenir; Plus kullanıcılarına davranışsal reklam gösterilmez.',
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Planını seç',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  _PlanCard(
                    title: 'Aylık',
                    price: _isLive
                        ? (_catalog.monthly?.price ?? 'Mağazada bulunamadı')
                        : 'Test planı • aylık',
                    detail: 'İstediğin zaman iptal et',
                    selected: _selectedPeriod == PlusBillingPeriod.monthly,
                    onTap: () => setState(
                      () => _selectedPeriod = PlusBillingPeriod.monthly,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _PlanCard(
                    title: 'Yıllık',
                    price: _isLive
                        ? (_catalog.yearly?.price ?? 'Mağazada bulunamadı')
                        : 'Test planı • yıllık',
                    detail: _isLive
                        ? 'Google Play tarafından faturalandırılır'
                        : 'Yalnızca demo yetki testi',
                    badge: 'En avantajlı',
                    selected: _selectedPeriod == PlusBillingPeriod.yearly,
                    onTap: () => setState(
                      () => _selectedPeriod = PlusBillingPeriod.yearly,
                    ),
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _isBusy ||
                            _entitlement.isActive ||
                            (_isLive && !_catalog.available)
                        ? null
                        : _activatePreview,
                    icon: const Icon(Icons.workspace_premium_rounded),
                    label: Text(
                      _entitlement.isActive
                          ? 'Plus aktif'
                          : _isLive
                              ? 'Google Play ile devam et'
                              : 'Test Plus’ı etkinleştir',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: OrtamColors.warning,
                      foregroundColor: Colors.black,
                      minimumSize: const Size.fromHeight(54),
                    ),
                  ),
                  TextButton(
                    onPressed: _isBusy ? null : _restore,
                    child: const Text('Satın alımları geri yükle'),
                  ),
                  if (_isLive && _entitlement.isActive)
                    TextButton.icon(
                      onPressed: _manageSubscription,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Aboneliği Google Play’de yönet'),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    _isLive
                        ? (_catalog.error ??
                            'Fiyat ve dönem Google Play’den alınır. Plus yalnız sunucu makbuz doğrulamasından sonra etkinleşir.')
                        : 'Demo modunda ücret alınmaz ve verilen test hakkı üretim hesabına taşınmaz.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: OrtamColors.textMuted,
                      fontSize: 11,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: OrtamColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OrtamColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: OrtamColors.warning.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: OrtamColors.warning),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: const TextStyle(
                    color: OrtamColors.textSecondary,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.title,
    required this.price,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.badge,
  });

  final String title;
  final String price;
  final String detail;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? OrtamColors.warning.withValues(alpha: 0.10)
          : OrtamColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: selected ? OrtamColors.warning : OrtamColors.border,
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? OrtamColors.warning : OrtamColors.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 8),
                          Chip(
                            label: Text(badge!),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: const TextStyle(color: OrtamColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Text(price, style: const TextStyle(fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }
}
