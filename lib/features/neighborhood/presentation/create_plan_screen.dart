import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/core/widgets/ortam_segmented_tabs.dart';
import 'package:ortam_app/core/widgets/primary_action_button.dart';
import 'package:ortam_app/features/neighborhood/data/local_plan_store.dart';
import 'package:ortam_app/features/neighborhood/data/neighborhood_catalog_store.dart';
import 'package:ortam_app/features/neighborhood/domain/neighborhood_data.dart';
import 'package:ortam_app/features/profile/data/local_profile_store.dart';
import 'package:ortam_app/features/university/data/local_campus_feed_store.dart';

class CreatePlanScreen extends StatefulWidget {
  const CreatePlanScreen({this.initialNeighborhoodId, super.key});

  final String? initialNeighborhoodId;

  @override
  State<CreatePlanScreen> createState() => _CreatePlanScreenState();
}

class _CreatePlanScreenState extends State<CreatePlanScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _venueController = TextEditingController();
  String _category = 'Kahve';
  String _neighborhoodId = 'konyaalti';
  double _capacity = 6;
  DateTime _date = DateTime.now();
  TimeOfDay _time = const TimeOfDay(hour: 20, minute: 0);
  PlanVisibility _visibility = PlanVisibility.public;
  bool _isSaving = false;
  bool _loadingNeighborhoods = true;
  List<NeighborhoodInfo> _neighborhoods = const [];

  @override
  void initState() {
    super.initState();
    _loadNeighborhoods();
  }

  Future<void> _loadNeighborhoods() async {
    try {
      final neighborhoods = await NeighborhoodCatalogStore.load();
      if (!mounted) return;
      final candidate = widget.initialNeighborhoodId;
      setState(() {
        _neighborhoods = neighborhoods;
        if (candidate != null &&
            neighborhoods.any((item) => item.id == candidate)) {
          _neighborhoodId = candidate;
        } else if (neighborhoods.isNotEmpty) {
          _neighborhoodId = neighborhoods.first.id;
        }
        _loadingNeighborhoods = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingNeighborhoods = false);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _venueController.dispose();
    super.dispose();
  }

  Future<void> _selectDate() async {
    final selected = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      initialDate: _date,
    );
    if (selected != null && mounted) {
      setState(() => _date = selected);
    }
  }

  Future<void> _selectTime() async {
    final selected = await showTimePicker(context: context, initialTime: _time);
    if (selected != null && mounted) {
      setState(() => _time = selected);
    }
  }

  Future<void> _create() async {
    if (_isSaving || !_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _isSaving = true);

    try {
      final profile = await LocalProfileStore.load();
      var plan = await LocalPlanStore.create(
        neighborhoodId: _neighborhoodId,
        title: _titleController.text,
        category: _category,
        time: _formattedDateTime,
        venue: _venueController.text,
        capacity: _capacity.round(),
        hostName: profile.displayName,
        visibility: _visibility,
      );
      if (!mounted) {
        return;
      }

      final share = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: const Text('Plan oluşturuldu'),
              content: Text(
                plan.isPublic
                    ? 'Planın semt akışına eklendi. Dilersen Açık Toplulukta da paylaşabilir ve katılım isteklerini bildirimlerden yönetebilirsin.'
                    : 'Planın özel olarak oluşturuldu. Yalnızca doğrudan davet ettiğin kişiler erişebilir; açık akışlarda gösterilmez.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Planı gör'),
                ),
                if (plan.isPublic)
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    icon: const Icon(Icons.public_rounded),
                    label: const Text('Açık Toplulukta paylaş'),
                  ),
              ],
            ),
          ) ??
          false;

      if (share) {
        await LocalCampusFeedStore.sharePlanToOpenCommunity(
          authorId: 'current_user',
          authorName: profile.displayName,
          planId: plan.id,
          planTitle: plan.title,
        );
        plan = await LocalPlanStore.markSharedToCommunity(plan.id);
      }
      if (mounted) {
        context.pop(plan.id);
      }
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Plan oluşturulamadı. Tekrar dene.')),
      );
    }
  }

  String get _formattedDateTime {
    final now = DateTime.now();
    final sameDay = now.year == _date.year &&
        now.month == _date.month &&
        now.day == _date.day;
    final tomorrow =
        DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final isTomorrow = tomorrow.year == _date.year &&
        tomorrow.month == _date.month &&
        tomorrow.day == _date.day;
    final day = sameDay
        ? 'Bugün'
        : isTomorrow
            ? 'Yarın'
            : '${_date.day.toString().padLeft(2, '0')}.${_date.month.toString().padLeft(2, '0')}.${_date.year}';
    final hour = _time.hour.toString().padLeft(2, '0');
    final minute = _time.minute.toString().padLeft(2, '0');
    return '$day $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('Yeni plan'),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              TextFormField(
                controller: _titleController,
                enabled: !_isSaving,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Plan başlığı',
                  hintText: 'Kahve + sahil yürüyüşü',
                ),
                validator: (value) => (value?.trim().length ?? 0) < 4
                    ? 'En az 4 karakter gir.'
                    : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _category,
                decoration: const InputDecoration(labelText: 'Kategori'),
                items: const [
                  'Kahve',
                  'Müzik',
                  'Spor',
                  'Yemek',
                  'Oyun',
                  'Sosyalleşme',
                ]
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(value),
                      ),
                    )
                    .toList(),
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _category = value ?? _category),
              ),
              const SizedBox(height: 14),
              const Text(
                'Plan görünürlüğü',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              IgnorePointer(
                ignoring: _isSaving,
                child: Opacity(
                  opacity: _isSaving ? 0.55 : 1,
                  child: OrtamSegmentedTabs(
                    items: const [
                      OrtamTabItem(
                        label: 'Herkese açık',
                        icon: Icons.public_rounded,
                      ),
                      OrtamTabItem(
                        label: 'Özel',
                        icon: Icons.lock_outline_rounded,
                      ),
                    ],
                    selectedIndex: _visibility == PlanVisibility.public ? 0 : 1,
                    onChanged: (index) => setState(
                      () => _visibility = index == 0
                          ? PlanVisibility.public
                          : PlanVisibility.private,
                    ),
                    accentColor: OrtamColors.neighborhood,
                    compact: true,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                _visibility == PlanVisibility.public
                    ? 'Semt akışında görünür. Açık Toplulukta paylaşırsan katılmak isteyenler önce sana istek gönderir.'
                    : 'Semt ve Açık Topluluk akışında görünmez. Yalnızca davet bağlantısı olan kişiler erişir.',
                style: const TextStyle(
                  color: OrtamColors.textSecondary,
                  fontSize: 12,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: _neighborhoods.isEmpty ? null : _neighborhoodId,
                decoration: const InputDecoration(labelText: 'Semt'),
                items: _neighborhoods
                    .map(
                      (item) => DropdownMenuItem(
                        value: item.id,
                        child: Text(item.name),
                      ),
                    )
                    .toList(),
                onChanged: _isSaving || _loadingNeighborhoods
                    ? null
                    : (value) => setState(
                          () => _neighborhoodId = value ?? _neighborhoodId,
                        ),
              ),
              if (!_loadingNeighborhoods && _neighborhoods.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Plan oluşturmak için aktif bir semt bulunamadı.',
                    style: TextStyle(color: OrtamColors.danger),
                  ),
                ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _venueController,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Buluşma noktası',
                  hintText: 'Beach Park ana giriş',
                ),
                validator: (value) => (value?.trim().length ?? 0) < 3
                    ? 'Buluşma noktasını yaz.'
                    : null,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _selectDate,
                      icon: const Icon(Icons.calendar_month_outlined),
                      label: Text(_formattedDateTime.split(' ').first),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isSaving ? null : _selectTime,
                      icon: const Icon(Icons.schedule_rounded),
                      label: Text(
                        '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                'Kapasite: ${_capacity.round()} kişi',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              Slider(
                value: _capacity,
                min: 2,
                max: 12,
                divisions: 10,
                label: _capacity.round().toString(),
                activeColor: OrtamColors.neighborhood,
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _capacity = value),
              ),
              const SizedBox(height: 22),
              PrimaryActionButton(
                label: _isSaving ? 'Yayınlanıyor...' : 'Planı oluştur',
                icon: _isSaving
                    ? Icons.hourglass_top_rounded
                    : Icons.publish_rounded,
                onPressed:
                    _isSaving || _loadingNeighborhoods || _neighborhoods.isEmpty
                        ? null
                        : _create,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
