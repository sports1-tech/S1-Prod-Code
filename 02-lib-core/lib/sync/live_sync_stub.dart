/// Non-web stub — no cross-tab sync.
class LiveSync {
  static String? read() => null;

  static void write(String json) {}

  static void clear() {}

  static void listen(void Function(String json) onRemote) {}
}
