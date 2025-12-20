import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:notes_agenda/services/big_threshold.dart';

/// Bouton qui ouvre un dialogue pour régler le seuil global "grosses dépenses".
/// Ce seuil est partagé entre les écrans (via BigThreshold).
class ThresholdButton extends StatelessWidget {
  final String label;
  const ThresholdButton({super.key, this.label = 'Seuil grosses dépenses'});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      icon: const Icon(Icons.filter_alt, size: 18),
      label: Text(label),
      onPressed: () => _openDialog(context),
    );
  }

  Future<void> _openDialog(BuildContext context) async {
    final nf = NumberFormat.decimalPattern('fr_FR');
    final initial = BigThreshold.I.value.value;
    final ctl = TextEditingController(
      text: initial > 0 ? nf.format(initial.round()) : '',
    );
    double local = initial;

    double _parseEuro(String s) {
      var t = s.trim();
      t = t.replaceAll('\u00A0', ' ');
      t = t.replaceAll('€', '');
      t = t.replaceAll(' ', '');
      t = t.replaceAll(',', '.');
      t = t.replaceAll(RegExp(r'[^0-9\.\-]'), '');
      if (t.isEmpty || t == '-') return 0.0;
      return double.tryParse(t) ?? 0.0;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) {
          return AlertDialog(
            title: const Text('Seuil grosses dépenses'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: ctl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Montant (€)',
                    hintText: 'ex. 500',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setLocal(() => local = _parseEuro(v)),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in const [100, 200, 300, 500, 1000, 2000])
                      ActionChip(
                        label: Text(nf.format(p)),
                        onPressed: () => setLocal(() {
                          local = p.toDouble();
                          ctl.text = nf.format(p);
                        }),
                      ),
                    ActionChip(
                      label: const Text('Désactiver'),
                      onPressed: () => setLocal(() {
                        local = 0;
                        ctl.text = '';
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Si le seuil est défini (> 0), les dépenses strictement supérieures '
                  'à ce montant seront exclues des vues concernées.',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () async {
                  await BigThreshold.I.set(local);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Appliquer'),
              ),
            ],
          );
        },
      ),
    );
  }
}