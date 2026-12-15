import 'dart:async';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

/// Quyền duy nhất app xin: chỉ đọc ghi tệp do chính app tạo (Drive và Sheets).
const String driveFileScope = 'https://www.googleapis.com/auth/drive.file';

/// Lỗi khi Google chưa cấp quyền mà không được hỏi người dùng.
class GoogleAuthRequired implements Exception {
  const GoogleAuthRequired([this.message = 'Cần đăng nhập Google lại.']);
  final String message;
  @override
  String toString() => message;
}

/// Nguồn mã truy cập Google (sống khoảng 1 giờ, không có refresh token trên máy).
abstract interface class GoogleTokenSource {
  /// Trả về mã truy cập. [interactive] cho phép hiện màn hình chọn tài khoản
  /// và xin quyền; khi false mà cần hỏi thì ném [GoogleAuthRequired].
  Future<String> token({String? email, bool interactive = false});

  /// Bỏ mã đã hỏng khỏi bộ đệm của Google Play Services.
  Future<void> invalidate(String token);
}

/// Lấy mã qua `google_sign_in` (Android AuthorizationClient), không cần
/// Web client ID vì app gọi thẳng Drive API chứ không qua máy chủ riêng.
class GoogleSignInTokenSource implements GoogleTokenSource {
  GoogleSignInTokenSource();

  static Future<void>? _initialized;

  Future<void> _ensureInitialized() => _initialized ??= GoogleSignIn.instance
      .initialize()
      .catchError((Object error) {
        _initialized = null;
        throw error;
      });

  @override
  Future<String> token({String? email, bool interactive = false}) async {
    await _ensureInitialized();
    final ClientAuthorizationTokenData? data;
    try {
      data = await GoogleSignInPlatform.instance
          .clientAuthorizationTokensForScopes(
            ClientAuthorizationTokensForScopesParameters(
              request: AuthorizationRequestDetails(
                scopes: const <String>[driveFileScope],
                userId: null,
                email: email,
                promptIfUnauthorized: interactive,
              ),
            ),
          );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const GoogleAuthRequired('Bạn đã hủy đăng nhập Google.');
      }
      if (error.code == GoogleSignInExceptionCode.uiUnavailable) {
        throw const GoogleAuthRequired(
          'Cần mở app PetServe Z để đăng nhập Google lại.',
        );
      }
      throw GoogleAuthRequired(
        'Google từ chối đăng nhập: ${error.description ?? error.code.name}. '
        'Kiểm tra mã SHA-1 và tên gói trong Google Cloud.',
      );
    }
    final token = data?.accessToken;
    if (token == null || token.isEmpty) throw const GoogleAuthRequired();
    return token;
  }

  @override
  Future<void> invalidate(String token) async {
    await _ensureInitialized();
    await GoogleSignInPlatform.instance.clearAuthorizationToken(
      ClearAuthorizationTokenParams(accessToken: token),
    );
  }
}
