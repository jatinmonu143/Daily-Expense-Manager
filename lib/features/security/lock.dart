import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import '../../core/ui.dart';

abstract interface class DeviceKey {
  Future<int?> read();
  Future<bool> verify();
  Future<void> write(int? timeout);
}

class AndroidKey implements DeviceKey {
  final _storage = const FlutterSecureStorage();
  final _auth = LocalAuthentication();
  @override
  Future<int?> read() async {
    final text = await _storage.read(key: 'timeout');
    return text == null ? null : int.parse(text);
  }

  @override
  Future<bool> verify() async {
    try {
      return await _auth.isDeviceSupported() &&
          await _auth.authenticate(
            localizedReason:
                'Verify your identity to access Daily Expense Manager',
            persistAcrossBackgrounding: true,
          );
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> write(int? timeout) => timeout == null
      ? _storage.delete(key: 'timeout')
      : _storage.write(key: 'timeout', value: '$timeout');
}

class Gate extends ChangeNotifier {
  final DeviceKey device;
  int? timeout;
  bool locked, busy = false;
  DateTime? _background;
  Gate(this.device, this.timeout) : locked = timeout != null;
  void lifecycle(AppLifecycleState state) {
    if (busy || timeout == null) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _background ??= DateTime.now();
      if (timeout == 0) {
        locked = true;
        notifyListeners();
      }
    }
    if (state == AppLifecycleState.resumed && _background != null) {
      if (DateTime.now().difference(_background!).inMinutes >= timeout!) {
        locked = true;
        notifyListeners();
      }
      _background = null;
    }
  }

  Future<bool> authenticate({bool configure = false, int? minutes}) async {
    if (busy) return false;
    busy = true;
    notifyListeners();
    try {
      if (!await device.verify()) return false;
      if (configure) {
        await device.write(minutes);
        timeout = minutes;
      }
      locked = false;
      _background = null;
      return true;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

final gateProvider = Provider<Gate>(
  (ref) => throw StateError('Missing security configuration'),
);

class Protected extends ConsumerStatefulWidget {
  final Widget child;
  const Protected(this.child, {super.key});
  @override
  ConsumerState<Protected> createState() => _ProtectedState();
}

class _ProtectedState extends ConsumerState<Protected> {
  String? error;
  @override
  void initState() {
    super.initState();
    if (ref.read(gateProvider).locked) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unlock();
      });
    }
  }

  Future<void> unlock() async {
    final ok = await ref.read(gateProvider).authenticate();
    if (!ok && mounted) {
      setState(
        () => error =
            'Could not verify. Check your Android screen lock and try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final gate = ref.watch(gateProvider);
    return ListenableBuilder(
      listenable: gate,
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          Offstage(
            offstage: gate.locked,
            child: TickerMode(enabled: !gate.locked, child: widget.child),
          ),
          if (gate.locked)
            Material(
              color: Theme.of(context).scaffoldBackgroundColor,
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BadgeIcon(null, icon: Icons.lock_outline, size: 84),
                      gap,
                      Text(
                        'Daily Expense Manager',
                        style: context.fonts.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      gap,
                      if (error != null) Text(error!),
                      gap,
                      action('Unlock', gate.busy ? null : unlock),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class Privacy extends ConsumerWidget {
  const Privacy({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(gateProvider);
    void change(int? minutes) => attempt(context, () async {
      require(
        await gate.authenticate(configure: true, minutes: minutes),
        'Verification failed. Set up an Android PIN or biometric first.',
      );
    });
    return ListenableBuilder(
      listenable: gate,
      builder: (context, _) => screen('Privacy & lock', [
        const Panel([
          Text(
            'Your records live in private app storage on this device. The app lock uses Android credentials or biometrics. It does not encrypt the SQLite database. Anyone with access to an exported file can read it.',
          ),
        ]),
        Panel([
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('App lock'),
            value: gate.timeout != null,
            onChanged: gate.busy ? null : (v) => change(v ? 0 : null),
          ),
          if (gate.timeout != null) ...[
            const Text('Lock after leaving the app'),
            small,
            choices(
              ['Immediately', '1 minute', '5 minutes', '15 minutes'],
              gate.timeout == 0
                  ? 'Immediately'
                  : gate.timeout == 1
                  ? '1 minute'
                  : '${gate.timeout} minutes',
              (v) => change(int.tryParse(v.split(' ').first) ?? 0),
            ),
          ],
        ]),
      ]),
    );
  }
}
