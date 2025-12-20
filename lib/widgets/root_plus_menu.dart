import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/firestore_service.dart';
import '../screens/pdca_screen.dart';
import '../screens/hse/near_miss_form_screen.dart';
import '../screens/grid_notepad_screen.dart';
import '../screens/planning_screen.dart';
import '../screens/conges_screen.dart';
import '../screens/note_edit_screen.dart';
import '../screens/polycompetence_screen.dart' as rh; // ✅ import pour PolyCompetence

/// Drop-in helper to show the full '+' menu (scrollable, with submenus)
/// for root folders 1..10.
///
/// Intégration :
///   showRootPlusMenu(context: context, collectionName: widget.collectionName, baseColor: widget.baseColor);
Future<void> showRootPlusMenu({
  required BuildContext context,
  required String collectionName,
  required Color baseColor,
}) async {
  bool isRoot = const {'1','2','3','4','5','6','7','8','9','10'}.contains(collectionName);
  if (!isRoot) {
    // Fallback si jamais appelé hors 1..10
    return _addRubriqueDialog(context, collectionName);
  }

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.8,
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // L1 - actions directes
                ListTile(
                  leading: const Icon(Icons.create_new_folder_rounded),
                  title: const Text('Créer une rubrique'),
                  onTap: () {
                    Navigator.pop(context);
                    _addRubriqueDialog(context, collectionName);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.text_snippet_rounded),
                  title: const Text('Ajouter du texte libre'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      context: context,
                      collectionName: collectionName,
                      baseColor: baseColor,
                      rubriqueTitle: 'Texte libre',
                      itemType: 'page',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.grid_on_rounded),
                  title: const Text('Quadrillage'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      context: context,
                      collectionName: collectionName,
                      baseColor: baseColor,
                      rubriqueTitle: 'Quadrillage',
                      itemType: 'grid',
                    );
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.stacked_bar_chart_rounded),
                  title: const Text('PDCA'),
                  onTap: () async {
                    Navigator.pop(context);
                    await _createRubriqueAndOpenItem(
                      context: context,
                      collectionName: collectionName,
                      baseColor: baseColor,
                      rubriqueTitle: 'PDCA',
                      itemType: 'pdca',
                    );
                  },
                ),

                // L2 — RH
                ExpansionTile(
                  leading: const Icon(Icons.badge_rounded),
                  title: const Text('RH'),
                  children: [
                    ListTile(
                      leading: const Icon(Icons.calendar_month),
                      title: const Text('Planning'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Planning',
                          itemType: 'planning',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.grid_3x3_rounded),
                      title: const Text('Grille polycompétence'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Grille polycompétence',
                          itemType: 'polycompetence', // ✅ type dédié
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.beach_access_rounded),
                      title: const Text('Congés'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Congés',
                          itemType: 'conges',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.warning_amber_rounded),
                      title: const Text('Précurseurs conflits'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Précurseurs conflits',
                          itemType: 'page',
                        );
                      },
                    ),
                  ],
                ),

                // L2 — HSE
                ExpansionTile(
                  leading: const Icon(Icons.health_and_safety_rounded),
                  title: const Text('HSE'),
                  children: [
                    ListTile(
                      leading: const Icon(Icons.assignment_add_rounded),
                      title: const Text('Formulaire presqu-accident'),
                      onTap: () async {
                        Navigator.pop(context);
                        // Ouvre l'écran dédié (trame préremplie, sans logo)
                        Navigator.of(context).pushNamed(NearMissFormScreen.routeName);
                      },
                    ),

                    ListTile(
                      leading: const Icon(Icons.assignment_turned_in_rounded),
                      title: const Text('Formulaire RPS'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Formulaire RPS',
                          itemType: 'page',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.accessibility_new_rounded),
                      title: const Text('Formulaire TMS'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Formulaire TMS',
                          itemType: 'page',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.school_rounded),
                      title: const Text('Formation sécurité'),
                      onTap: () async {
                        Navigator.pop(context);
                        await _createRubriqueAndOpenItem(
                          context: context,
                          collectionName: collectionName,
                          baseColor: baseColor,
                          rubriqueTitle: 'Formation sécurité',
                          itemType: 'page',
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.report_rounded),
                      title: const Text("Formulaire presqu'accidents"),
  onTap: () async {
    Navigator.pop(context);
    Navigator.of(context).pushNamed(
      NearMissFormScreen.routeName,
      arguments: {
        'collectionName': collectionName,
        'baseColor': baseColor,
      },
    );
  },
                    ),
                    ExpansionTile(
                      leading: const Icon(Icons.shield_rounded),
                      title: const Text('Formulaire Audits sécurité'),
                      children: [
                        for (int n = 1; n <= 10; n++)
                          ListTile(
                            leading: const Icon(Icons.shield_rounded),
                            title: Text('Formulaire sécu poste $n'),
                            onTap: () async {
                              Navigator.pop(context);
                              final label = await _promptForText(
                                context,
                                title: 'Libellé du poste $n',
                                hint: 'ex: Emballage / Presse',
                                initialValue: 'Poste $n',
                              );
                              if (label == null || label.isEmpty) return;
                              await _createRubriqueAndOpenItem(
                                context: context,
                                collectionName: collectionName,
                                baseColor: baseColor,
                                rubriqueTitle: 'Formulaire sécu $label',
                                itemType: 'page',
                              );
                            },
                          ),
                      ],
                    ),
                  ],
                ),

                // L2 — Audits aux postes
                ExpansionTile(
                  leading: const Icon(Icons.assignment_turned_in_rounded),
                  title: const Text('Audits aux postes'),
                  children: [
                    for (int n = 1; n <= 10; n++)
                      ListTile(
                        leading: const Icon(Icons.fact_check_rounded),
                        title: Text('Formulaire audit poste $n'),
                        onTap: () async {
                          Navigator.pop(context);
                          final label = await _promptForText(
                            context,
                            title: 'Libellé du poste $n',
                            hint: 'ex: Découpe / Finition',
                            initialValue: 'Poste $n',
                          );
                          if (label == null || label.isEmpty) return;
                          await _createRubriqueAndOpenItem(
                            context: context,
                            collectionName: collectionName,
                            baseColor: baseColor,
                            rubriqueTitle: 'Formulaire audit $label',
                            itemType: 'page',
                          );
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _addRubriqueDialog(BuildContext context, String collectionName) async {
  final ctrl = TextEditingController();
  await showDialog(
    context: context,
    builder: (_) => AlertDialog(
      title: const Text('Nouvelle rubrique'),
      content: TextField(
        controller: ctrl,
        decoration: const InputDecoration(hintText: 'Titre de la rubrique', border: OutlineInputBorder()),
        autofocus: true,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ElevatedButton(
          onPressed: () async {
            final title = ctrl.text.trim();
            if (title.isNotEmpty) {
              await FirestoreService().addRubrique(collectionName, title);
            }
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Créer'),
        ),
      ],
    ),
  );
}

Future<String?> _promptForText(BuildContext context, {required String title, String? hint, String? initialValue}) async {
  final ctrl = TextEditingController(text: initialValue ?? '');
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        decoration: InputDecoration(hintText: hint ?? ''),
        autofocus: true,
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
        ElevatedButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

Future<void> _createRubriqueAndOpenItem({
  required BuildContext context,
  required String collectionName,
  required Color baseColor,
  required String rubriqueTitle,
  required String itemType,
  String? itemTitle,
}) async {
  final db = FirebaseFirestore.instance;
  // 1) rubrique
  final rubriqueRef = await db.collection(collectionName).add({
    'title': rubriqueTitle,
    'archived': false,
    'deleted': false,
    'createdAt': Timestamp.now(),
  });
  // 2) item
  final itemRef = await db.collection('$collectionName/${rubriqueRef.id}/items').add({
    'title': itemTitle ?? rubriqueTitle,
    'content': '',
    'type': itemType,
    'archived': false,
    'deleted': false,
    'createdAt': Timestamp.now(),
  });

  // 2bis) 💡 Pour polycompétence : créer la structure initiale attendue par l’écran
  if (itemType == 'polycompetence') {
    await itemRef.set({
      // listes vides prêtes à être remplies
      'employees': <Map<String, dynamic>>[], // [{id, name}] si tu veux pré-remplir plus tard
      'roles': <Map<String, dynamic>>[],     // [{id, title}]
      // matrice cases cochées: roleId -> (empId -> bool)
      'matrix': <String, Map<String, bool>>{},
      // options éventuelles
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  // 3) open
  if (itemType == 'pdca') {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PdcaScreen(docRef: itemRef, baseColor: baseColor),
    ));
  } else if (itemType == 'grid') {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => GridNotepadScreen(docRef: itemRef, baseColor: baseColor),
    ));
  } else if (itemType == 'planning') {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => PlanningScreen(docRef: itemRef, baseColor: baseColor),
    ));
  } else if (itemType == 'conges') {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => CongesScreen(docRef: itemRef, baseColor: baseColor),
    ));
  } else if (itemType == 'polycompetence') {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => rh.PolyCompetenceScreen(docRef: itemRef, color: baseColor),
    ));
  } else {
    // ignore: use_build_context_synchronously
    Navigator.push(context, MaterialPageRoute(
      builder: (_) => NoteEditScreen(
        initialTitle: itemTitle ?? rubriqueTitle,
        initialContent: '',
        baseColor: baseColor,
        onSave: (newTitle, newContent) async {
          await FirestoreService().updateItemInRubrique(
            parentCollection: collectionName,
            rubriqueId: rubriqueRef.id,
            itemId: itemRef.id,
            newTitle: newTitle,
            newContent: newContent,
          );
        },
      ),
    ));
  }
}
