import '../../data/api/file_service.dart';
import '../ui.dart';

/// Opens a stored file with a fresh short-lived link (`GET /v1/files/{id}/url`).
Future<void> openStoredFile(BuildContext context, String fileId) async {
  try {
    final url = await FileService.instance.url(fileId);
    if (context.mounted) await openExternal(context, url);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}
