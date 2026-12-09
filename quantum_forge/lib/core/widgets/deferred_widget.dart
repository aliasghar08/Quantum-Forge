import 'package:flutter/material.dart';

typedef DeferredWidgetBuilder = Widget Function();

/// Loads a Dart deferred library chunk on demand and displays a lightweight
/// dark-surface spinner until the chunk is ready.
class DeferredWidget extends StatefulWidget {
  final Future<void> Function() loadLibrary;
  final DeferredWidgetBuilder builder;

  const DeferredWidget({
    super.key,
    required this.loadLibrary,
    required this.builder,
  });

  @override
  State<DeferredWidget> createState() => _DeferredWidgetState();
}

class _DeferredWidgetState extends State<DeferredWidget> {
  late final Future<void> _future;

  @override
  void initState() {
    super.initState();
    _future = widget.loadLibrary();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.done) {
          return widget.builder();
        }
        return const Scaffold(
          backgroundColor: Color(0xFF070A12),
          body: Center(
            child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
          ),
        );
      },
    );
  }
}
