import '../../data/api/api_exception.dart';

/// Converts any thrown failure into a short, user-facing message.
String errorMessage(Object failure) {
  if (failure is ApiException) return failure.message;
  return 'Something went wrong. Please try again.';
}
