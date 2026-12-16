/// Usuario autenticado tal como lo devuelve `auth-service`.
class AuthUser {
  const AuthUser({required this.id, required this.email, this.displayName});

  /// Id del usuario en el backend (llega como número; se normaliza a texto).
  final String id;

  /// Correo con el que se inició sesión.
  final String email;

  /// Nombre visible configurado en el backend (puede faltar).
  final String? displayName;

  /// Nombre listo para la UI: el del perfil o, si no hay, el correo.
  String get name {
    final value = displayName?.trim();
    return (value == null || value.isEmpty) ? email : value;
  }

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id']?.toString() ?? '',
      email: (json['email'] as String?)?.trim() ?? '',
      displayName: (json['displayName'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
  };

  @override
  bool operator ==(Object other) =>
      other is AuthUser &&
      other.id == id &&
      other.email == email &&
      other.displayName == displayName;

  @override
  int get hashCode => Object.hash(id, email, displayName);

  @override
  String toString() => 'AuthUser(id: $id, email: $email)';
}
