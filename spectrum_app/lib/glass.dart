import 'dart:ui';
import 'package:flutter/material.dart';

/// Colour spectrum behind every screen, so the glass has something to blur.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child});
  final Widget child;
  Widget blob(Alignment a, Color c) => Align(
      alignment: a,
      child: Container(width: 340, height: 340, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withAlpha(0)]))));
  @override
  Widget build(BuildContext context) => Container(
      color: const Color(0xFF141233),
      child: Stack(children: [
        blob(const Alignment(-1.6, -1), const Color(0xFF7B5CFF)),
        blob(const Alignment(1.7, -.3), const Color(0xFF00C2D1)),
        blob(const Alignment(-1.2, .8), const Color(0xFFFF5C8A)),
        blob(const Alignment(1.4, 1.2), const Color(0xFFFFB347)),
        Positioned.fill(child: child),
      ]));
}

class Glass extends StatelessWidget {
  const Glass({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Material(
                  color: Colors.white.withAlpha(28),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22), side: BorderSide(color: Colors.white.withAlpha(60))),
                  child: Padding(padding: const EdgeInsets.all(16), child: SizedBox(width: double.infinity, child: child))))));
}

/// Placeholder mark. Replace with your logo image.
class Logo extends StatelessWidget {
  const Logo({super.key, this.size = 40});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(size / 3), gradient: const SweepGradient(colors: [Colors.pinkAccent, Colors.amber, Colors.cyan, Colors.deepPurpleAccent, Colors.pinkAccent])));
}

class Field {
  Field(this.key, this.label, {this.value = '', this.options, this.secret = false, this.lines = 1});
  final String key, label;
  String value;
  final Map<String, String>? options;
  final bool secret;
  final int lines;
}

Future<Map<String, dynamic>?> ask(BuildContext context, String title, List<Field> fields) => showDialog<Map<String, dynamic>>(
    context: context,
    builder: (c) => AlertDialog(
            backgroundColor: const Color(0xEE24204D),
            title: Text(title),
            content: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [for (final f in fields) input(f)])),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(c, <String, dynamic>{for (final f in fields) f.key: f.value}), child: const Text('Save')),
            ]));

Widget input(Field f) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: f.options != null
        ? DropdownButtonFormField<String>(
            value: f.value,
            isExpanded: true,
            decoration: InputDecoration(labelText: f.label),
            items: [for (final o in f.options!.entries) DropdownMenuItem(value: o.key, child: Text(o.value))],
            onChanged: (v) => f.value = v!)
        : TextFormField(initialValue: f.value, obscureText: f.secret, maxLines: f.lines, decoration: InputDecoration(labelText: f.label), onChanged: (v) => f.value = v));

Future<void> guard(BuildContext context, Future<void> Function() job) async {
  try {
    await job();
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
  }
}
