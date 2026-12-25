// Advising model — mirrors GET /student/advising.

import '../../core/json/json_read.dart';

class OfferedCourse {
  final String? code;
  final String? title;
  final double? credit;
  final String? group;
  final String? offeredTrimester;
  final bool mandatory;

  const OfferedCourse({
    this.code,
    this.title,
    this.credit,
    this.group,
    this.offeredTrimester,
    this.mandatory = false,
  });

  factory OfferedCourse.fromJson(Map<String, dynamic> j) => OfferedCourse(
        code: readString(j['code']),
        title: readString(j['title']),
        credit: readDouble(j['credit']),
        group: readString(j['group']),
        offeredTrimester: readString(j['offered_trimester']),
        mandatory: j['mandatory'] == true,
      );
}

class AdvisingData {
  final List<OfferedCourse> offered;
  final List<OfferedCourse> taken;
  const AdvisingData({this.offered = const [], this.taken = const []});

  factory AdvisingData.fromJson(Map<String, dynamic> j) => AdvisingData(
        offered: readList(j['offered'], OfferedCourse.fromJson),
        taken: readList(j['taken'], OfferedCourse.fromJson),
      );
}
