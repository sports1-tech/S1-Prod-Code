/// Non-web stub — sessions are in-memory only.
class SessionStore {
  static final Map<String, String> _memory = {};

  static String? read(String key) => _memory[key];

  static void write(String key, String value) => _memory[key] = value;

  static void clear(String key) => _memory.remove(key);
}
