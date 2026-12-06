import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../data/models/event_model.dart';
import '../widgets/event_network_image.dart';

/// Deterministic Future AI fallback. It is deliberately not an LLM claim:
/// filtering and entity data come from the authenticated event repository.
class FutureAiDiscoveryPanel extends StatefulWidget {
  const FutureAiDiscoveryPanel({super.key, required this.events});
  final List<EventModel> events;
  @override
  State<FutureAiDiscoveryPanel> createState() => _FutureAiDiscoveryPanelState();
}

class _FutureAiDiscoveryPanelState extends State<FutureAiDiscoveryPanel> {
  double _budget = 100;
  bool _weekend = false;
  String? _city;

  List<EventModel> get _results {
    final now = DateTime.now();
    return widget.events
        .where((event) {
          final date = DateTime.tryParse(event.start.local);
          if (date == null || date.isBefore(now)) return false;
          if (_weekend &&
              (date.weekday != DateTime.saturday &&
                  date.weekday != DateTime.sunday)) return false;
          if (_city != null && (event.venue?.address?.city ?? '') != _city)
            return false;
          final cost = event.ticketClasses.isEmpty
              ? null
              : event.ticketClasses.first.cost;
          if (!event.isFree && cost != null && cost.value > _budget)
            return false;
          return event.status == null ||
              event.status == 'published' ||
              event.status == 'approved' ||
              event.status == 'scheduled' ||
              event.status == 'sold_out';
        })
        .take(8)
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final cities = widget.events
        .map((e) => e.venue?.address?.city)
        .whereType<String>()
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final results = _results;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: AppColors.purple.withValues(alpha: .2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.auto_awesome, color: AppColors.purple),
          const SizedBox(width: 8),
          const Expanded(
              child: Text('Future AI discovery',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
          Text('${results.length} matches',
              style: const TextStyle(color: AppColors.textMuted))
        ]),
        const SizedBox(height: 4),
        const Text('Deterministic recommendations from published event data.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          FilterChip(
              label: const Text('This weekend'),
              selected: _weekend,
              onSelected: (v) => setState(() => _weekend = v)),
          DropdownButton<String>(
              value: _city,
              hint: const Text('City'),
              items: [
                const DropdownMenuItem<String>(
                    value: null, child: Text('All cities')),
                ...cities.map(
                    (city) => DropdownMenuItem(value: city, child: Text(city)))
              ],
              onChanged: (v) => setState(() => _city = v))
        ]),
        Row(children: [
          const Text('Budget'),
          Expanded(
              child: Slider(
                  value: _budget,
                  min: 0,
                  max: 500,
                  divisions: 20,
                  label: _budget.toStringAsFixed(0),
                  onChanged: (v) => setState(() => _budget = v))),
          Text(_budget.toStringAsFixed(0))
        ]),
        if (results.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text('No published events match these filters.'),
          )
        else
          SizedBox(
            height: 132,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: results.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final event = results[i];
                return SizedBox(
                  width: 220,
                  child: Card(
                    elevation: 0,
                    child: InkWell(
                      onTap: () =>
                          context.push('/event/${event.id}', extra: event),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(children: [
                        SizedBox(
                          width: 72,
                          height: double.infinity,
                          child: ClipRRect(
                            borderRadius: const BorderRadius.horizontal(
                                left: Radius.circular(12)),
                            child: EventNetworkImage.forEvent(event),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: Text(event.name.text,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 10),
        Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
                onPressed: () => context.push('/ft-services'),
                icon: const Icon(Icons.handyman_outlined),
                label: const Text('Explore equipment'))),
      ]),
    );
  }
}
