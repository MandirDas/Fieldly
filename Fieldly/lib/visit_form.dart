import 'capacity.dart';

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';

import 'store.dart';
import 'visuals.dart';

class VisitForm extends StatefulWidget {
  const VisitForm(this.store, {super.key});
  final VisitStore store;
  @override
  State<VisitForm> createState() => _VisitFormState();
}

class _VisitFormState extends State<VisitForm> {
  final shop = TextEditingController(), note = TextEditingController();
  int? outcome;
  bool busy = false, validate = false;
  Uint8List? photo;
  String? message;

  @override
  void dispose() {
    shop.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> pick() async {
    FocusScope.of(context).unfocus();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Take photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Choose from library'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (!mounted || source == null) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 75,
        requestFullMetadata: false,
      );
      if (file == null) return;
      if (await file.length() > 1500000) {
        message = 'Choose a smaller photo (under 1.5 MB).';
        return;
      }
      photo = await file.readAsBytes();
    } catch (_) {
      message = 'Photo unavailable. Check permissions or choose another image.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      validate = true;
      message = null;
    });
    if (shop.text.trim().isEmpty || outcome == null) return;
    setState(() => busy = true);
    try {
      await widget.store.save(shop.text, outcome!, note.text, photo: photo);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          busy = false;
          message =
              error is StorageFull ||
                  error.toString().toLowerCase().contains('quota')
              ? 'Storage full. Remove the photo or free space and retry.'
              : 'Couldn’t save. Check device storage and try again.';
        });
      }
    }
  }

  Widget label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10, top: 22),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: ink,
      ),
    ),
  );
  Widget choice(int i) {
    final item = outcomes[i];
    final selected = outcome == i;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? green : Colors.white,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() => outcome = i),
            child: Padding(
              padding: const EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        item.icon,
                        color: selected ? lime : item.color,
                        size: 26,
                      ),
                      const Spacer(),
                      if (selected)
                        const Icon(Icons.check_circle, color: lime, size: 18),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text(
          'Log a visit',
          style: TextStyle(fontWeight: FontWeight.bold, color: ink),
        ),
      ),
      body: AbsorbPointer(
        absorbing: busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            label('Shop name'),
            TextField(
              controller: shop,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) {
                if (validate) setState(() {});
              },
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.storefront_outlined),
                hintText: 'Enter shop name',
                errorText: validate && shop.text.trim().isEmpty
                    ? 'Enter a shop name'
                    : null,
              ),
            ),
            label('Outcome'),
            for (final i in [0, 2])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    choice(i),
                    const SizedBox(width: 10),
                    choice(i + 1),
                  ],
                ),
              ),
            if (validate && outcome == null)
              const Text(
                'Choose an outcome',
                style: TextStyle(color: Colors.red),
              ),
            label('Note (optional)'),
            TextField(
              controller: note,
              minLines: 2,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Anything to remember?',
              ),
            ),
            const SizedBox(height: 14),
            if (photo != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.memory(
                  photo!,
                  height: 140,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const Text('Unable to preview photo'),
                ),
              ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: pick,
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: Text(
                    photo == null ? 'Add shop photo' : 'Change photo',
                  ),
                ),
                const Spacer(),
                if (photo != null)
                  IconButton(
                    tooltip: 'Remove photo',
                    onPressed: () => setState(() => photo = null),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                message!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          SizedBox(
            width: double.infinity,
            child: ActionBar(
              label: busy ? 'Please wait…' : 'Save visit',
              icon: Icons.check_rounded,
              action: busy ? null : save,
            ),
          ),
        ],
      ),
    ),
  );
}
