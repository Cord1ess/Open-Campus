// Notices model — mirrors GET /student/notices.

import '../../core/json/json_read.dart';

class Notice {
  final String? noticeId;
  final String? title;
  final String? description;
  final String? type;
  final String? postedBy;
  final String? postedDate;
  final String? filePath;

  const Notice({
    this.noticeId,
    this.title,
    this.description,
    this.type,
    this.postedBy,
    this.postedDate,
    this.filePath,
  });

  /// UCAM dates come as "/Date(1719000000000)/"; format to a short date, else
  /// return the raw string.
  String get when {
    final raw = postedDate ?? '';
    final m = RegExp(r'/Date\((\d+)').firstMatch(raw);
    if (m != null) {
      final ms = int.tryParse(m.group(1)!);
      if (ms != null) {
        final d = DateTime.fromMillisecondsSinceEpoch(ms);
        return '${d.day}/${d.month}/${d.year}';
      }
    }
    return raw;
  }

  factory Notice.fromJson(Map<String, dynamic> j) => Notice(
        noticeId: readString(j['notice_id']),
        title: readString(j['title']),
        description: readString(j['description']),
        type: readString(j['type']),
        postedBy: readString(j['posted_by']),
        postedDate: readString(j['posted_date']),
        filePath: readString(j['file_path']),
      );
}

class NoticesData {
  final List<Notice> notices;
  const NoticesData({this.notices = const []});

  factory NoticesData.fromJson(Map<String, dynamic> j) => NoticesData(
        notices: readList(j['notices'], Notice.fromJson),
      );
}
