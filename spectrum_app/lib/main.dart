import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'api.dart';
import 'glass.dart';
import 'player.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await restore();
  runApp(MaterialApp(
      title: 'Social Spectrum Academy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF14708F), brightness: Brightness.dark).copyWith(primary: const Color(0xFFE2B94F), onPrimary: const Color(0xFF14163F), secondary: const Color(0xFFA8DDD6)), scaffoldBackgroundColor: Colors.transparent),
      builder: (_, child) => Backdrop(child: child!),
      home: const Home()));
}

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _Home();
}

class _Home extends State<Home> {
  Map? me, data;
  int? classId;
  int tab = 0;
  bool loading = true, signup = false;
  final auth = [
    Field('name', 'Full name'),
    Field('role', 'I am a', value: 'student', options: {'student': 'Student', 'teacher': 'Teacher'}),
    Field('teacherCode', 'Teacher invite code (teachers only)'),
    Field('email', 'Email'),
    Field('password', 'Password (8+ characters)', secret: true),
  ];

  bool get teacher => me!['user']['role'] == 'teacher';
  Map get current => (me!['classes'] as List).firstWhere((c) => c['id'] == classId);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => guard(context, load));
  }

  Future<void> load() async {
    try {
      final m = await api('/me') as Map;
      final ids = [for (final c in m['classes']) c['id'] as int];
      final id = ids.contains(classId) ? classId : (ids.isEmpty ? null : ids.first);
      final d = id == null ? null : await api('/classes/$id') as Map;
      setState(() {
        me = m;
        classId = id;
        data = d;
      });
    } on ApiError catch (e) {
      if (e.status != 401) rethrow;
      setState(() => me = null);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void send(String path, [String method = 'POST', Map<String, dynamic>? body]) => guard(context, () async {
        await api(path, method, body);
        await load();
      });

  Future<void> form(String title, List<Field> fields, String path, [String method = 'POST']) async {
    final body = await ask(context, title, fields);
    if (body != null) send(path, method, body);
  }

  Future<void> remove(String path) async {
    if (await ask(context, 'Delete permanently?', []) != null) send(path, 'DELETE');
  }

  Widget button(String label, VoidCallback onTap) => TextButton(onPressed: onTap, child: Text(label));

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (me == null) return login();
    return Scaffold(
      appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: const Row(children: [Logo(size: 30), SizedBox(width: 10), Text('Social Spectrum')]),
          actions: [
            IconButton(
                tooltip: teacher ? 'New class' : 'Join class',
                icon: const Icon(Icons.add),
                onPressed: () => teacher
                    ? form('New class', [Field('name', 'Class name'), Field('subject', 'Subject')], '/classes')
                    : form('Join class', [Field('code', 'Class code')], '/join')),
            IconButton(
                tooltip: 'Sign out',
                icon: const Icon(Icons.logout),
                onPressed: () {
                  classId = null;
                  tab = 0;
                  send('/logout');
                }),
          ]),
      body: RefreshIndicator(
          onRefresh: () => guard(context, load),
          child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, children: [
              for (final c in me!['classes'])
                ChoiceChip(
                    label: Text(c['name']),
                    selected: c['id'] == classId,
                    onSelected: (_) {
                      classId = c['id'];
                      guard(context, load);
                    })
            ]),
            const SizedBox(height: 12),
            if (data == null)
              Glass(child: Text(teacher ? 'Tap + to create your first class.' : 'Tap + and enter your class code.'))
            else ...[
              Glass(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(current['name'], style: Theme.of(context).textTheme.headlineMedium),
                Text('${current['subject']}, taught by ${current['teacher']}'),
                if (teacher) SelectableText('Class code: ${current['code']}  (${data!['students']} students)'),
              ])),
              ...[home, folders, lectures, feed][tab](),
            ],
          ])),
      bottomNavigationBar: NavigationBar(
          backgroundColor: Colors.white.withAlpha(25),
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() => tab = i),
          destinations: const [NavigationDestination(icon: Icon(Icons.home), label: 'Home'), NavigationDestination(icon: Icon(Icons.folder), label: 'Study'), NavigationDestination(icon: Icon(Icons.play_circle), label: 'Classes'), NavigationDestination(icon: Icon(Icons.forum), label: 'Community')]),
    );
  }

  Widget login() => Scaffold(
      body: Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Glass(
                      child: Column(children: [
                    const Logo(size: 150),
                    const SizedBox(height: 12),
                    const Text('Social Spectrum Academy', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFA8DDD6), fontSize: 24, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 16),
                    for (final f in signup ? auth : auth.sublist(3)) KeyedSubtree(key: ValueKey(f.key), child: input(f)),
                    FilledButton(
                        onPressed: () => send(signup ? '/register' : '/login', 'POST', {for (final f in auth) f.key: f.value}),
                        child: Text(signup ? 'Create account' : 'Sign in')),
                    button(signup ? 'I have an account' : 'Create an account', () => setState(() => signup = !signup)),
                  ]))))));

  List<Field> noteFields([Map? n]) => [
        Field('title', 'Title', value: n?['title'] ?? ''),
        if (n == null) Field('type', 'Type', value: 'text', options: {'text': 'Text', 'link': 'Link'}),
        if (n?['type'] != 'file') Field('body', 'Text or link address', value: n?['body'] ?? '', lines: 4),
      ];

  List<Widget> folders() => [
        if (teacher) FilledButton(onPressed: () => form('New folder', [Field('title', 'Folder title')], '/classes/$classId/folders'), child: const Text('Create folder')),
        const SizedBox(height: 12),
        if ((data!['folders'] as List).isEmpty) const Glass(child: Text('No folders yet.')),
        for (final f in data!['folders'])
          Glass(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f['title'], style: Theme.of(context).textTheme.titleLarge),
            if (teacher)
              Wrap(children: [
                button(f['issued'] == 1 ? 'Withdraw' : 'Issue to students', () => send('/folders/${f['id']}', 'PATCH', {'issued': f['issued'] != 1})),
                button('Add note', () => form('New note', noteFields(), '/folders/${f['id']}/notes')),
                button('Add test', () => form('New test', [Field('title', 'Test name'), Field('text', 'Question, then options. Mark the answer with *. Blank line between questions.', lines: 8)], '/folders/${f['id']}/tests')),
                button('Delete', () => remove('/folders/${f['id']}')),
              ]),
            for (final x in f['tests'])
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.quiz),
                  title: Text(x['title']),
                  subtitle: Text(teacher ? (x['results'] as List).map((r) => '${r['name']}: ${r['score']}/${x['questions'].length}').join('\n') : x['score'] == null ? 'Tap to attempt' : 'Score ${x['score']}/${x['questions'].length}'),
                  trailing: teacher ? IconButton(icon: const Icon(Icons.delete), onPressed: () => remove('/tests/${x['id']}')) : null,
                  onTap: teacher || x['score'] != null ? null : () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => TestScreen(x)));
                    if (mounted) guard(context, load);
                  }),
            for (final n in f['notes']) ...[
              const Divider(),
              Text(n['title'], style: const TextStyle(fontWeight: FontWeight.bold)),
              if (n['type'] == 'file') Text('${n['filename']} (download on the web app)') else SelectableText(n['body']),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (n['type'] == 'link') button('Copy link', () => Clipboard.setData(ClipboardData(text: n['body']))),
                if (teacher) ...[
                  Text('Read by ${n['readers']} of ${data!['students']}'),
                  button('Edit', () => form('Edit note', noteFields(n), '/notes/${n['id']}', 'PUT')),
                  button('Delete', () => remove('/notes/${n['id']}')),
                ] else
                  button(n['done'] == 1 ? '✓ Read' : 'Mark as read', () => send('/notes/${n['id']}/progress', 'PUT', {'done': n['done'] != 1})),
              ]),
            ],
          ])),
      ];

  List<Widget> home() {
    final all = [for (final f in data!['folders']) ...f['notes']];
    final done = all.where((n) => n['done'] == 1).length;
    final news = (data!['posts'] as List).where((p) => p['role'] == 'teacher').take(3);
    Widget tile(IconData icon, String label, int to, Color c) => Expanded(
        child: InkWell(
            onTap: () => setState(() => tab = to),
            child: Glass(child: Column(children: [CircleAvatar(backgroundColor: c, child: Icon(icon, color: const Color(0xFFF3D27A))), const SizedBox(height: 8), Text(label)]))));
    return [
      Text('Hello, ${me!['user']['name']}', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      Row(children: [tile(Icons.menu_book, 'Study', 1, const Color(0xFF8E1F45)), const SizedBox(width: 8), tile(Icons.play_arrow, 'Classes', 2, const Color(0xFF2E2A8C)), const SizedBox(width: 8), tile(Icons.forum, 'Doubts', 3, const Color(0xFF2F7D3A))]),
      if (!teacher) Glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Your progress: $done of ${all.length} notes read'), const SizedBox(height: 8), LinearProgressIndicator(value: all.isEmpty ? 0 : done / all.length)])),
      for (final p in news) Glass(child: ListTile(leading: const Icon(Icons.campaign), title: Text(p['body']), subtitle: Text(p['name']))),
    ];
  }

  List<Widget> lectures() {
    final list = [for (final f in data!['folders']) for (final n in f['notes']) if (n['type'] == 'link' && videoId(n['body']) != null) (f, n)];
    return [
      if (list.isEmpty) const Glass(child: Text('No video classes yet. Teachers add a YouTube link as a note in Study.')),
      for (final (f, n) in list)
        InkWell(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => Player(videoId(n['body'])!, n['title'], classId!, f['id']))),
            child: Glass(child: Column(children: [Image.network('https://img.youtube.com/vi/${videoId(n['body'])}/hqdefault.jpg', height: 180, width: double.infinity, fit: BoxFit.cover), ListTile(leading: const Icon(Icons.play_circle), title: Text(n['title']), subtitle: Text(f['title']))]))),
    ];
  }

  List<Widget> feed() => [
        FilledButton(
            onPressed: () => form('New post', [
                  Field('body', 'Ask or share something', lines: 3),
                  Field('folderId', 'Topic', options: {'': 'Whole class', for (final f in data!['folders']) '${f['id']}': f['title']}),
                ], '/classes/$classId/posts'),
            child: const Text('Write a post')),
        const SizedBox(height: 12),
        for (final p in data!['posts'])
          Glass(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${p['name']} (${p['role']})${p['folder'] == null ? '' : ' in ${p['folder']}'}', style: const TextStyle(fontWeight: FontWeight.bold)),
            Text(p['body']),
            Wrap(spacing: 6, children: [
              for (final e in ['👍', '❤️', '💡', '❓']) reaction(p, e),
            ]),
            for (final c in p['comments']) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${c['name']}: ${c['body']}')),
            button('Comment', () => form('Comment', [Field('body', 'Your comment')], '/posts/${p['id']}/comments')),
          ])),
      ];

  Widget reaction(Map p, String e) {
    final r = (p['reactions'] as List).where((x) => x['emoji'] == e).firstOrNull;
    return FilterChip(label: Text('$e ${r?['n'] ?? ''}'), selected: r?['mine'] == 1, onSelected: (_) => send('/posts/${p['id']}/react', 'POST', {'emoji': e}));
  }
}
