import '../../booking/domain/entities/doctor.dart';

/// Ngữ cảnh phòng khám gửi kèm câu hỏi: chỉ chuyên khoa + tên bác sĩ.
/// KHÔNG chứa tên, số điện thoại hay lịch hẹn của khách.
class ChatContext {
  const ChatContext({this.specialties = const [], this.doctors = const []});

  /// Lấy từ danh sách bác sĩ của `DoctorsController`.
  factory ChatContext.fromDoctors(List<Doctor> list) {
    final specialties = <String>{
      for (final d in list)
        if (d.specialty.trim().isNotEmpty) d.specialty.trim(),
    }.toList()
      ..sort();
    return ChatContext(
      specialties: specialties,
      doctors: [
        for (final d in list)
          if (d.name.trim().isNotEmpty)
            ChatDoctor(name: d.name.trim(), specialty: d.specialty.trim()),
      ],
    );
  }

  static const empty = ChatContext();

  final List<String> specialties;
  final List<ChatDoctor> doctors;

  Map<String, dynamic> toJson() => {
        'specialties': specialties,
        'doctors': [for (final d in doctors) d.toJson()],
      };
}

/// Bác sĩ trong ngữ cảnh chat.
class ChatDoctor {
  const ChatDoctor({required this.name, required this.specialty});

  final String name;
  final String specialty;

  Map<String, dynamic> toJson() => {'name': name, 'specialty': specialty};
}
