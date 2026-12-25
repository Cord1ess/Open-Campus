// UIU public notices model — mirrors GET /calendar/notices/uiu?page=N.

import '../../core/json/json_read.dart';

class UiuNotice {
  final String title;
  final String url;
  final String? dateText;
  const UiuNotice({required this.title, required this.url, this.dateText});

  factory UiuNotice.fromJson(Map<String, dynamic> j) => UiuNotice(
        title: readString(j['title']) ?? '',
        url: readString(j['url']) ?? '',
        dateText: readString(j['date_text']),
      );
}

class UiuNoticesData {
  final List<UiuNotice> notices;
  final int page;
  final int totalPages;
  const UiuNoticesData({
    this.notices = const [],
    this.page = 1,
    this.totalPages = 1,
  });

  factory UiuNoticesData.fromJson(Map<String, dynamic> j) => UiuNoticesData(
        notices: readList(j['notices'], UiuNotice.fromJson),
        page: readInt(j['page']) ?? 1,
        totalPages: readInt(j['total_pages']) ?? 1,
      );
}
