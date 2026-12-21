import 'user_role.dart';

class AppUser {
  const AppUser({
    required this.id,
    required this._phone,
    this._email = '',
    required this.fullName,
    required this.language,
    required this.role,
  });

  final String id;
  final String _phone;
  final String _email;

  // Older cached profiles and mock sessions stored email in the phone field.
  String get phone => _phone.contains('@') ? '' : _phone;
  String get email =>
      _email.isNotEmpty ? _email : (_phone.contains('@') ? _phone : '');

  final String fullName;
  final String language;
  final UserRole role;
}
