import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/brand.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'data/providers.dart';
import 'data/repo.dart';
import 'screens/home_shell.dart';
import 'widgets/common.dart';

class DahabApp extends StatelessWidget {
  const DahabApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        locale: const Locale('ar', 'EG'),
        supportedLocales: const [Locale('ar', 'EG'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const AuthGate(),
      );
}

/// 1) the shop's account on this device  2) which employee is working  3) the app.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authProvider);
    return auth.when(
      loading: () => const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(body: Center(child: Text('$e'))),
      data: (user) {
        if (user == null) return const LoginScreen();
        if (ref.watch(meProvider) == null) return const StaffGate();
        return const HomeShell();
      },
    );
  }
}

// ---------------------------------------------------------------- shop account
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController(), _pass = TextEditingController();
  bool _busy = false, _create = false;
  String _err = '';

  Future<void> _go() async {
    setState(() { _busy = true; _err = ''; });
    try {
      final a = FirebaseAuth.instance;
      if (_create) {
        await a.createUserWithEmailAndPassword(email: _email.text.trim(), password: _pass.text);
      } else {
        await a.signInWithEmailAndPassword(email: _email.text.trim(), password: _pass.text);
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _err = switch (e.code) {
            'invalid-credential' || 'wrong-password' || 'user-not-found' => 'الإيميل أو الباسورد غلط',
            'email-already-in-use' => 'الإيميل ده عامل حساب قبل كده — ادخل بيه',
            'weak-password' => 'الباسورد ضعيف — ٦ حروف أو أرقام على الأقل',
            'network-request-failed' => 'مفيش نت — أول دخول لازم يبقى فيه نت',
            _ => e.message ?? e.code,
          });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
              const _Logo(),
              const Gap(8),
              const _Brand(),
              const Gap(18),
              Text(_create ? 'إنشاء حساب المحل' : 'دخول حساب المحل', textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              const Gap(6),
              Text('حساب واحد للمحل بتدخل بيه على كل الأجهزة، وبعدين كل موظف بيدخل باسمه ورقمه السري.',
                  textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
              const Gap(18),
              TextField(controller: _email, keyboardType: TextInputType.emailAddress, textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'إيميل المحل')),
              const Gap(),
              TextField(controller: _pass, obscureText: true, textDirection: TextDirection.ltr,
                  decoration: const InputDecoration(labelText: 'الباسورد'), onSubmitted: (_) => _go()),
              if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
                  child: Text(_err, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600))),
              const Gap(16),
              FilledButton(onPressed: _busy ? null : _go, child: Text(_create ? 'إنشاء ودخول' : 'دخول')),
              TextButton(onPressed: () => setState(() => _create = !_create),
                  child: Text(_create ? 'عندي حساب — دخول' : 'أول مرة؟ اعمل حساب للمحل')),
            ]),
          ),
        ),
      );
}

class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Column(children: [
        const Text(appName, textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
        Text(appTagline, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
      ]);
}

class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) => Center(
        child: Container(
          width: 64, height: 64,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [AppColors.goldBright, AppColors.gold]),
            borderRadius: BorderRadius.circular(18),
          ),
          alignment: Alignment.center,
          child: const Text(appLetter, style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900)),
        ),
      );
}

// ---------------------------------------------------------------- who is working
class StaffGate extends ConsumerStatefulWidget {
  const StaffGate({super.key});
  @override
  ConsumerState<StaffGate> createState() => _StaffGateState();
}

class _StaffGateState extends ConsumerState<StaffGate> {
  String? _pick;
  final _pin = TextEditingController(), _name = TextEditingController(), _shop = TextEditingController();
  String _err = '';

  void _enter(List<Staff> active) {
    final repo = ref.read(repoProvider);
    final pin = _pin.text.trim();
    if (active.isEmpty) {
      if (_shop.text.trim().isEmpty) return setState(() => _err = 'اكتب اسم المحل');
      if (_name.text.trim().isEmpty) return setState(() => _err = 'اكتب اسمك');
      if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) return setState(() => _err = 'الرقم السري من ٤ لـ ٨ أرقام');
      final id = repo.saveStaff(name: _name.text, role: Role.owner, pin: pin);
      repo.saveShop(Shop(name: _shop.text.trim()));
      ref.read(sessionProvider.notifier).signIn(id);
      return;
    }
    final s = active.cast<Staff?>().firstWhere((x) => x!.id == _pick, orElse: () => null);
    if (s == null) return setState(() => _err = 'اختار اسمك الأول');
    if (Repo.hashPin(s.id, pin) != s.pinHash) {
      _pin.clear();
      return setState(() => _err = 'الرقم السري غلط');
    }
    ref.read(sessionProvider.notifier).signIn(s.id);
  }

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(staffListProvider);
    return Scaffold(
      body: staff.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (list) {
          final active = list.where((s) => s.active).toList();
          final setup = active.isEmpty;
          if (active.length == 1 && _pick == null) _pick = active.first.id;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(24), children: [
                const _Logo(),
                const Gap(16),
                Text(setup ? 'أول مرة؟ اعمل حساب صاحب المحل' : 'مين بيشتغل دلوقتي؟', textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const Gap(16),
                if (setup) ...[
                  TextField(controller: _shop, decoration: const InputDecoration(labelText: 'اسم المحل', hintText: 'هيظهر في الفواتير والتقارير')),
                  const Gap(),
                  TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسمك (هتبقى صاحب المحل)')),
                ]
                else
                  Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                    for (final s in active)
                      ChoiceChip(label: Text(s.name), selected: _pick == s.id, onSelected: (_) => setState(() => _pick = s.id)),
                  ]),
                const Gap(),
                TextField(
                  controller: _pin, obscureText: true, keyboardType: TextInputType.number, textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 22, letterSpacing: 8),
                  decoration: InputDecoration(labelText: setup ? 'اختار رقم سري (٤ أرقام أو أكتر)' : 'الرقم السري'),
                  onSubmitted: (_) => _enter(active),
                ),
                if (_err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10),
                    child: Text(_err, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600))),
                const Gap(16),
                FilledButton(onPressed: () => _enter(active), child: Text(setup ? 'إنشاء ودخول' : 'دخول')),
                TextButton(onPressed: () => FirebaseAuth.instance.signOut(), child: const Text('خروج من حساب المحل')),
              ]),
            ),
          );
        },
      ),
    );
  }
}
