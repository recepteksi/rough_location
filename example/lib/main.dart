import 'package:material_ui/material_ui.dart';
import 'package:rough_location/rough_location.dart';

void main() => runApp(const MaterialApp(home: NearMe()));

/// A "use my location" button that is only there where it can work.
class NearMe extends StatefulWidget {
  /// The only screen.
  const NearMe({super.key});

  @override
  State<NearMe> createState() => _NearMeState();
}

class _NearMeState extends State<NearMe> {
  bool _available = false;
  bool _busy = false;
  String _text = '';

  @override
  void initState() {
    super.initState();
    RoughLocation.available().then((bool a) {
      if (mounted) setState(() => _available = a);
    });
  }

  Future<void> _find() async {
    setState(() => _busy = true);
    final LocationAnswer a = await RoughLocation.find();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _text = switch (a.result) {
        LocationResult.found =>
          'Near ${a.latitude!.toStringAsFixed(2)}, '
              '${a.longitude!.toStringAsFixed(2)}',
        LocationResult.denied => 'You said no. Pick your town by hand.',
        LocationResult.off => 'Location is switched off on this device.',
        LocationResult.unavailable => 'No position came. Try again later.',
      };
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('rough_location')),
    body: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: <Widget>[
          if (_available)
            FilledButton(
              onPressed: _busy ? null : _find,
              child: Text(_busy ? 'Looking…' : 'Use my location'),
            )
          else
            const Text('This device cannot tell its position'),
          Text(_text),
        ],
      ),
    ),
  );
}
