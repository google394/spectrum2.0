import 'dart:async';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'api.dart';
import 'glass.dart';

String? videoId(String url) => RegExp(r'(?:youtu\.be/|v=|/live/|/embed/)([\w-]{11})').firstMatch(url)?.group(1);

/// Video class with a doubt chat that refreshes every 6 seconds.
class Player extends StatefulWidget {
  const Player(this.id, this.title, this.classId, this.folderId, {super.key});
  final String id, title;
  final int classId, folderId;
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> {
  late final video = YoutubePlayerController.fromVideoId(videoId: widget.id, autoPlay: true, params: const YoutubePlayerParams(showFullscreenButton: true));
  final box = TextEditingController();
  List chat = [];
  Timer? timer;

  Future<void> load() async {
    try {
      final d = await api('/classes/${widget.classId}');
      if (mounted) setState(() => chat = (d['posts'] as List).where((p) => p['folder_id'] == widget.folderId).toList());
    } catch (_) {} // the next tick retries
  }

  @override
  void initState() {
    super.initState();
    load();
    timer = Timer.periodic(const Duration(seconds: 6), (_) => load());
  }

  @override
  void dispose() {
    timer?.cancel();
    video.close();
    box.dispose();
    super.dispose();
  }

  Future<void> send() => guard(context, () async {
        if (box.text.trim().isEmpty) return;
        await api('/classes/${widget.classId}/posts', 'POST', {'body': box.text, 'folderId': widget.folderId});
        box.clear();
        await load();
      });

  @override
  Widget build(BuildContext context) => Backdrop(
      child: Scaffold(
          appBar: AppBar(backgroundColor: Colors.transparent, title: Text(widget.title)),
          body: Column(children: [
            YoutubePlayer(controller: video, aspectRatio: 16 / 9),
            Expanded(child: ListView(reverse: true, children: [for (final p in chat) ListTile(dense: true, title: Text(p['body']), subtitle: Text(p['name']))])),
            SafeArea(child: Padding(padding: const EdgeInsets.all(8), child: TextField(controller: box, onSubmitted: (_) => send(), decoration: InputDecoration(hintText: 'Ask a doubt', suffixIcon: IconButton(icon: const Icon(Icons.send), onPressed: send))))),
          ])));
}

class TestScreen extends StatefulWidget {
  const TestScreen(this.test, {super.key});
  final Map test;
  @override
  State<TestScreen> createState() => _TestState();
}

class _TestState extends State<TestScreen> {
  final picked = <int, int>{};
  bool busy = false;

  Future<void> submit() => guard(context, () async {
        setState(() => busy = true);
        try {
          final r = await api('/tests/${widget.test['id']}/submit', 'POST', {'answers': [for (var i = 0; i < widget.test['questions'].length; i++) picked[i]]});
          if (!mounted) return;
          await showDialog(context: context, builder: (c) => AlertDialog(title: Text('You scored ${r['score']} of ${r['total']}'), actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Done'))]));
          if (mounted) Navigator.pop(context);
        } finally {
          if (mounted) setState(() => busy = false);
        }
      });

  @override
  Widget build(BuildContext context) => Backdrop(
      child: Scaffold(
          appBar: AppBar(backgroundColor: Colors.transparent, title: Text(widget.test['title'])),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            for (final (i, q) in (widget.test['questions'] as List).indexed)
              Glass(child: Column(children: [
                Text('${i + 1}. ${q['q']}'),
                for (final (j, o) in (q['options'] as List).indexed) RadioListTile<int>(value: j, groupValue: picked[i], title: Text(o), onChanged: (v) => setState(() => picked[i] = v!)),
              ])),
            FilledButton(onPressed: busy ? null : submit, child: const Text('Submit test')),
          ])));
}
