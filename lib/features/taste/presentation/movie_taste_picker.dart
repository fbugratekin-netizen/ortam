import 'package:flutter/material.dart';
import 'package:ortam_app/core/theme/ortam_colors.dart';
import 'package:ortam_app/features/taste/data/movie_taste_store.dart';
import 'package:ortam_app/features/taste/domain/movie_taste.dart';

class MovieTastePicker extends StatefulWidget {
  const MovieTastePicker({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: OrtamColors.surface,
        showDragHandle: true,
        builder: (_) => const FractionallySizedBox(
          heightFactor: .9,
          child: MovieTastePicker(),
        ),
      );

  @override
  State<MovieTastePicker> createState() => _MovieTastePickerState();
}

class _MovieTastePickerState extends State<MovieTastePicker> {
  final _controller = TextEditingController();
  List<MovieTasteOption> _selected = const [];
  List<MovieTasteOption> _results = const [];
  bool _loading = true;
  bool _searching = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final selected = await MovieTasteStore.loadSelected();
      if (mounted) setState(() => _selected = selected);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _search() async {
    final query = _controller.text.trim();
    if (query.length < 2 || _searching) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final results = await MovieTasteStore.search(query);
      if (mounted) setState(() => _results = results);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  void _toggle(MovieTasteOption movie) {
    final exists = _selected.any((value) => value.id == movie.id);
    if (!exists && _selected.length >= 20) return;
    setState(() {
      _selected = exists
          ? _selected.where((value) => value.id != movie.id).toList()
          : [..._selected, movie];
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await MovieTasteStore.save(_selected);
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Film zevklerimi düzenle',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 5),
            const Text(
              'Filmler TMDB kataloğundan doğrulanır; yönetmen, tür ve temalar benzerlik hesabına otomatik eklenir.',
              style: TextStyle(color: OrtamColors.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _search(),
              decoration: InputDecoration(
                hintText: 'Film ara',
                suffixIcon: IconButton(
                  onPressed: _searching ? null : _search,
                  icon: _searching
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Seçilenler (${_selected.length}/20)',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            if (_selected.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _selected.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, index) => InputChip(
                    label: Text('${index + 1}. ${_selected[index].title}'),
                    onDeleted: () => _toggle(_selected[index]),
                  ),
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(_error!,
                    style: const TextStyle(color: OrtamColors.danger)),
              ),
            const SizedBox(height: 6),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? const Center(
                          child: Text(
                            'Doğrulanmış film eklemek için arama yap.',
                            style: TextStyle(color: OrtamColors.textSecondary),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _results.length,
                          itemBuilder: (_, index) {
                            final movie = _results[index];
                            final selected =
                                _selected.any((value) => value.id == movie.id);
                            return CheckboxListTile(
                              value: selected,
                              onChanged: (_) => _toggle(movie),
                              title: Text(movie.title),
                              subtitle: Text(
                                [movie.releaseYear, movie.originalTitle]
                                    .where((value) => value.isNotEmpty)
                                    .join(' • '),
                              ),
                            );
                          },
                        ),
            ),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 17,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              label: const Text('Film zevklerimi kaydet'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
