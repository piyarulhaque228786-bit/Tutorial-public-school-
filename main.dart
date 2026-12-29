import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:http/http.dart' as http;
import 'firebase_options.dart';

// दोनों मैनेजर के नंबर (firestore.rules में भी यही डालें)
const admins = ['+919000000001', '+919000000002'];
const aiModel = 'gemini-3.8-flash';
const subjects = ['गणित', 'विज्ञान', 'सामाजिक विज्ञान', 'हिंदी', 'अंग्रेज़ी'];

final db = FirebaseFirestore.instance;
final auth = FirebaseAuth.instance;
final messenger = GlobalKey<ScaffoldMessengerState>();
void say(String m) => messenger.currentState?.showSnackBar(SnackBar(content: Text(m)));

void main() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    runApp(MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF4F7CFF), brightness: Brightness.dark),
      home: const Gate(),
    ));
  }, (e, s) {
    debugPrint('$e\n$s');
    say('कुछ गड़बड़ हुई, दोबारा कोशिश करें');
  });
}

Widget page(String title, List<Widget> children, {List<Widget>? actions, Widget? fab}) => Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      floatingActionButton: fab,
      body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: children)),
    );
Widget field(TextEditingController c, String label, [TextInputType? type]) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(controller: c, keyboardType: type,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())));
Widget wait(AsyncSnapshot s) => Scaffold(body: Center(child: s.hasError
    ? const Text('डेटा नहीं खुला। इंटरनेट जाँचें और ऐप दोबारा खोलें।')
    : const CircularProgressIndicator()));
void go(BuildContext c, Widget w) => Navigator.push(c, MaterialPageRoute(builder: (_) => w));
String full(String n) => '+91${n.replaceAll(RegExp(r'\D'), '')}';

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: auth.authStateChanges(),
      builder: (_, a) {
        final u = a.data;
        if (u == null) return const Login();
        return StreamBuilder(
            stream: db.doc('users/${u.uid}').snapshots(),
            builder: (_, s) {
              if (!s.hasData) return wait(s);
              if (s.data!.exists) return const Home();
              return FutureBuilder(
                  future: db.collection('users').where('parentPhone', isEqualTo: u.phoneNumber).get(),
                  builder: (_, p) {
                    if (!p.hasData) return wait(p);
                    if (p.data!.docs.isEmpty) return const Profile();
                    return page('आपके बच्चे का स्कोर', [for (final d in p.data!.docs) ...scoreTiles(d.data())],
                        actions: [logout()]);
                  });
            });
      });
}

Widget logout() => IconButton(onPressed: auth.signOut, icon: const Icon(Icons.logout));
List<Widget> scoreTiles(Map<String, dynamic> d) => [
      ListTile(title: Text('${d['name']}', style: const TextStyle(fontSize: 22))),
      for (final v in (d['best'] as Map? ?? {}).values)
        Card(child: ListTile(title: Text('${v['title']}'), trailing: Text('${v['score']}/${v['total']}'))),
    ];

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _Login();
}

class _Login extends State<Login> {
  final phone = TextEditingController(), otp = TextEditingController();
  String? vid;
  Future<void> submit() async {
    try {
      if (vid == null) {
        if (full(phone.text).length != 13) return say('10 अंकों का नंबर डालें');
        await auth.verifyPhoneNumber(
          phoneNumber: full(phone.text),
          verificationCompleted: (c) async => auth.signInWithCredential(c),
          verificationFailed: (e) => say(e.message ?? 'OTP नहीं भेजा जा सका'),
          codeSent: (id, _) { if (mounted) setState(() => vid = id); },
          codeAutoRetrievalTimeout: (_) {},
        );
      } else {
        await auth.signInWithCredential(
            PhoneAuthProvider.credential(verificationId: vid!, smsCode: otp.text.trim()));
      }
    } catch (_) {
      say('लॉगिन नहीं हुआ, दोबारा कोशिश करें');
    }
  }

  @override
  Widget build(BuildContext context) => page('लॉगिन', [
        const Text('बच्चे अपना नंबर डालें। अभिभावक वही नंबर डालें जो बच्चे ने आपका दिया है।'),
        const SizedBox(height: 16),
        field(phone, 'मोबाइल नंबर', TextInputType.phone),
        if (vid != null) field(otp, 'OTP', TextInputType.number),
        FilledButton(onPressed: submit, child: Text(vid == null ? 'OTP भेजें' : 'लॉगिन करें')),
      ]);
}

class Profile extends StatefulWidget {
  const Profile({super.key});
  @override
  State<Profile> createState() => _Profile();
}

class _Profile extends State<Profile> {
  final name = TextEditingController(), parent = TextEditingController();
  Future<void> save() async {
    final u = auth.currentUser!;
    final p = full(parent.text);
    if (name.text.trim().isEmpty || p.length != 13 || p == u.phoneNumber) {
      return say('नाम और अभिभावक का अलग नंबर डालें');
    }
    try {
      await db.doc('users/${u.uid}').set(
          {'name': name.text.trim(), 'phone': u.phoneNumber, 'parentPhone': p, 'best': {}});
    } catch (_) {
      say('सेव नहीं हुआ');
    }
  }

  @override
  Widget build(BuildContext context) => page('अपनी जानकारी', [
        field(name, 'आपका नाम'),
        field(parent, 'अभिभावक का मोबाइल नंबर', TextInputType.phone),
        FilledButton(onPressed: save, child: const Text('सेव करें')),
      ], actions: [logout()]);
}

class Home extends StatelessWidget {
  const Home({super.key});
  @override
  Widget build(BuildContext context) => page('Class 10 टेस्ट', [
        for (final s in subjects)
          Card(child: ListTile(title: Text(s), trailing: const Icon(Icons.chevron_right),
              onTap: () => go(context, Chapters(s)))),
      ], actions: [
        IconButton(icon: const Icon(Icons.leaderboard), onPressed: () => go(context, const Board())),
        logout(),
      ], fab: admins.contains(auth.currentUser?.phoneNumber)
          ? FloatingActionButton.extended(onPressed: () => go(context, const Import()), label: const Text('PDF जोड़ें'))
          : null);
}

class Chapters extends StatelessWidget {
  final String subject;
  const Chapters(this.subject, {super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: db.collection('chapters').where('subject', isEqualTo: subject).snapshots(),
      builder: (_, s) {
        if (!s.hasData) return wait(s);
        final docs = s.data!.docs.toList()
          ..sort((a, b) => (a['number'] as int).compareTo(b['number'] as int));
        return page(subject, [
          if (docs.isEmpty) const Text('अभी कोई चैप्टर नहीं जोड़ा गया है।'),
          for (final d in docs)
            Card(child: ListTile(title: Text('${d['number']}. ${d['title']}'),
                onTap: () => go(context, Quiz(d.id, d.data())))),
        ]);
      });
}

class Quiz extends StatefulWidget {
  final String id;
  final Map<String, dynamic> chapter;
  const Quiz(this.id, this.chapter, {super.key});
  @override
  State<Quiz> createState() => _Quiz();
}

class _Quiz extends State<Quiz> {
  int i = 0, score = 0;
  int? picked;
  bool done = false;
  List get qs => widget.chapter['questions'] as List;

  Future<void> save() async {
    final uid = auth.currentUser!.uid;
    final ref = db.doc('users/$uid');
    try {
      await db.runTransaction((t) async {
        final d = (await t.get(ref)).data()!;
        final best = Map<String, dynamic>.from(d['best'] ?? {});
        if ((best[widget.id]?['score'] ?? -1) >= score) return;
        best[widget.id] = {'title': widget.chapter['title'], 'score': score, 'total': qs.length};
        final points = best.values.fold<int>(0, (n, v) => n + (v['score'] as int));
        t.update(ref, {'best': best});
        t.set(db.doc('board/$uid'), {'name': d['name'], 'points': points});
      });
    } catch (_) {
      say('स्कोर सेव नहीं हुआ, इंटरनेट जाँचें');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (done) return page('रिज़ल्ट', [Center(child: Text('$score / ${qs.length}', style: const TextStyle(fontSize: 56)))]);
    final q = qs[i];
    return page('सवाल ${i + 1}/${qs.length}', [
      Text(q['q'], style: const TextStyle(fontSize: 20)),
      const SizedBox(height: 16),
      for (var k = 0; k < 4; k++)
        Card(
          color: picked == null ? null : k == q['answer'] ? Colors.green.shade800
              : k == picked ? Colors.red.shade800 : null,
          child: ListTile(title: Text(q['options'][k]), onTap: picked != null ? null : () => setState(() {
                picked = k;
                if (k == q['answer']) score++;
              })),
        ),
      if (picked != null)
        FilledButton(
            onPressed: () {
              if (i + 1 < qs.length) {
                setState(() { i++; picked = null; });
              } else {
                setState(() => done = true);
                save();
              }
            },
            child: Text(i + 1 < qs.length ? 'अगला' : 'रिज़ल्ट देखें')),
    ]);
  }
}

class Board extends StatelessWidget {
  const Board({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: db.collection('board').orderBy('points', descending: true).limit(200).snapshots(),
      builder: (_, s) {
        if (!s.hasData) return wait(s);
        return page('लीडरबोर्ड', [
          for (final (n, d) in s.data!.docs.indexed)
            ListTile(leading: CircleAvatar(child: Text('${n + 1}')), title: Text(d['name']),
                trailing: Text('${d['points']} अंक')),
        ]);
      });
}

class Import extends StatefulWidget {
  const Import({super.key});
  @override
  State<Import> createState() => _Import();
}

class _Import extends State<Import> {
  final number = TextEditingController(), title = TextEditingController(), link = TextEditingController();
  String subject = subjects.first;
  List<Map<String, dynamic>> qs = [];
  bool busy = false;

  Future<void> convert() async {
    setState(() => busy = true);
    try {
      var url = link.text.trim();
      final id = RegExp(r'drive\.google\.com/file/d/([\w-]+)').firstMatch(url)?.group(1);
      if (id != null) url = 'https://drive.google.com/uc?export=download&id=$id';
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
      if (r.statusCode != 200 || r.bodyBytes.length > 14000000 ||
          !String.fromCharCodes(r.bodyBytes.take(4)).startsWith('%PDF')) {
        throw 'लिंक से PDF नहीं मिली (public लिंक, 14 MB से कम)';
      }
      final model = FirebaseAI.googleAI().generativeModel(
          model: aiModel,
          generationConfig: GenerationConfig(
              responseMimeType: 'application/json',
              responseSchema: Schema.array(items: Schema.object(properties: {
                'q': Schema.string(),
                'options': Schema.array(items: Schema.string()),
                'answer': Schema.integer(description: 'सही विकल्प का index 0-3'),
              }))));
      final res = await model.generateContent([
        Content.multi([
          InlineDataPart('application/pdf', r.bodyBytes),
          TextPart('इस PDF के सभी प्रश्नों को उसी भाषा में 4 विकल्प वाले MCQ में बदलो।'),
        ])
      ]);
      qs = [
        for (final q in jsonDecode(res.text!) as List)
          if ((q['options'] as List).length == 4 && q['answer'] >= 0 && q['answer'] < 4)
            Map<String, dynamic>.from(q)
      ];
      if (qs.isEmpty) say('कोई प्रश्न नहीं मिला');
    } catch (e) {
      say('बदल नहीं पाया: $e');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> publish() async {
    final n = int.tryParse(number.text);
    if (n == null || title.text.trim().isEmpty) return say('चैप्टर नंबर और नाम डालें');
    try {
      await db.collection('chapters').add(
          {'subject': subject, 'number': n, 'title': title.text.trim(), 'questions': qs});
      say('चैप्टर जुड़ गया');
      if (mounted) Navigator.pop(context);
    } catch (_) {
      say('सेव नहीं हुआ');
    }
  }

  @override
  Widget build(BuildContext context) => page('PDF से टेस्ट', [
        DropdownMenu<String>(initialSelection: subject, onSelected: (v) => subject = v ?? subject,
            dropdownMenuEntries: [for (final s in subjects) DropdownMenuEntry(value: s, label: s)]),
        const SizedBox(height: 12),
        field(number, 'चैप्टर नंबर', TextInputType.number),
        field(title, 'चैप्टर का नाम'),
        field(link, 'PDF का लिंक'),
        FilledButton(onPressed: busy ? null : convert, child: Text(busy ? 'बदल रहा है…' : 'प्रश्न बनाएं')),
        if (qs.isNotEmpty) const Text('हर सही उत्तर जाँचें। गलत हो तो सही विकल्प दबाएं।'),
        for (final q in qs)
          Card(child: Column(children: [
            ListTile(title: Text(q['q']), trailing: IconButton(
                icon: const Icon(Icons.delete), onPressed: () => setState(() => qs.remove(q)))),
            for (var k = 0; k < 4; k++)
              ListTile(dense: true, title: Text(q['options'][k]),
                  trailing: k == q['answer'] ? const Icon(Icons.check, color: Colors.green) : null,
                  onTap: () => setState(() => q['answer'] = k)),
          ])),
        if (qs.isNotEmpty) FilledButton(onPressed: publish, child: const Text('टेस्ट चालू करें')),
      ]);
}
