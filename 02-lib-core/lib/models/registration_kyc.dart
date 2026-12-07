/// Player details collected at tournament registration.
class RegistrationKyc {
  final String name;
  final String phone;
  final String email;
  final int age;

  /// Player agreed to WhatsApp updates for this tournament.
  final bool whatsappUpdates;

  const RegistrationKyc({
    required this.name,
    required this.phone,
    required this.email,
    required this.age,
    this.whatsappUpdates = true,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        'email': email,
        'age': age,
        'whatsappUpdates': whatsappUpdates,
      };

  factory RegistrationKyc.fromJson(Map<String, dynamic> m) {
    // Current shape.
    if (m.containsKey('age')) {
      return RegistrationKyc(
        name: m['name'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        age: (m['age'] as num?)?.toInt() ?? 0,
        whatsappUpdates: m['whatsappUpdates'] as bool? ?? true,
      );
    }
    // Older saved registrations — best-effort mapping.
    var age = 0;
    final dob = m['dateOfBirth'];
    if (dob is String) {
      final born = DateTime.tryParse(dob);
      if (born != null) {
        final now = DateTime.now();
        age = now.year - born.year;
        if (now.month < born.month ||
            (now.month == born.month && now.day < born.day)) {
          age--;
        }
      }
    }
    return RegistrationKyc(
      name: m['emergencyName'] as String? ?? '',
      phone: m['phone'] as String? ?? '',
      email: '',
      age: age,
      whatsappUpdates: m['whatsappUpdates'] as bool? ?? true,
    );
  }
}

enum PaymentStatus { free, pending, paid, failed }

extension PaymentStatusX on PaymentStatus {
  String get name => switch (this) {
        PaymentStatus.free => 'free',
        PaymentStatus.pending => 'pending',
        PaymentStatus.paid => 'paid',
        PaymentStatus.failed => 'failed',
      };

  static PaymentStatus parse(String? raw) => switch (raw) {
        'paid' => PaymentStatus.paid,
        'pending' => PaymentStatus.pending,
        'failed' => PaymentStatus.failed,
        _ => PaymentStatus.free,
      };
}

/// Organiser check-in on tournament day.
enum AttendanceStatus { present, absent }

extension AttendanceStatusX on AttendanceStatus {
  String get name => switch (this) {
        AttendanceStatus.present => 'present',
        AttendanceStatus.absent => 'absent',
      };

  static AttendanceStatus? parse(String? raw) => switch (raw) {
        'present' => AttendanceStatus.present,
        'absent' => AttendanceStatus.absent,
        _ => null,
      };
}

/// Where entry-fee payouts go for this tournament (host bank).
class OrganizerPayout {
  final String accountHolderName;
  final String ifsc;
  final String accountLast4;

  const OrganizerPayout({
    required this.accountHolderName,
    required this.ifsc,
    required this.accountLast4,
  });

  bool get isConfigured =>
      accountHolderName.isNotEmpty &&
      ifsc.isNotEmpty &&
      accountLast4.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'accountHolderName': accountHolderName,
        'ifsc': ifsc,
        'accountLast4': accountLast4,
      };

  factory OrganizerPayout.fromJson(Map<String, dynamic>? m) {
    if (m == null) {
      return const OrganizerPayout(
          accountHolderName: '', ifsc: '', accountLast4: '');
    }
    return OrganizerPayout(
      accountHolderName: m['accountHolderName'] as String? ?? '',
      ifsc: m['ifsc'] as String? ?? '',
      accountLast4: m['accountLast4'] as String? ?? '',
    );
  }
}
