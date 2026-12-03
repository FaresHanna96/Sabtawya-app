import '../../core/utils/app_failure.dart';
import '../supabase/db.dart';

/// A servant who can be given children of a class.
class FollowServant {
  const FollowServant(
      {required this.classId, required this.id, required this.name});

  final String classId;
  final String id;
  final String name;

  factory FollowServant.fromMap(Map<String, dynamic> map) => FollowServant(
        classId: '${map['class_id']}',
        id: '${map['servant_id']}',
        name: '${map['full_name'] ?? ''}',
      );
}

/// One line of the «وزّع بالتساوي» preview.
class FollowMove {
  const FollowMove({
    required this.childId,
    required this.childName,
    required this.servantId,
    required this.servantName,
    required this.byLocation,
  });

  final String childId;
  final String childName;
  final String servantId;
  final String servantName;

  /// Placed by where the child lives, not by name.
  final bool byLocation;

  factory FollowMove.fromMap(Map<String, dynamic> map) => FollowMove(
        childId: '${map['child_id']}',
        childName: '${map['child_name'] ?? ''}',
        servantId: '${map['servant_id']}',
        servantName: '${map['servant_name'] ?? ''}',
        byLocation: map['by_location'] == true,
      );
}

/// الخادم المتابع: who follows which child (migration 20261211001).
class FollowRepository {
  const FollowRepository();

  /// Empty when it cannot be read (offline, or a database without the
  /// migration): the screens then look as they did before.
  Future<List<FollowServant>> servantsOrNone(Iterable<String> classIds) async {
    try {
      final data = await Db.client.rpc('class_follow_servants',
          params: {'p_class_ids': classIds.toList()});
      return rows(data).map(FollowServant.fromMap).toList();
    } catch (_) {
      return const <FollowServant>[];
    }
  }

  /// Gives [childIds] to [servantId]; null leaves them with nobody.
  Future<void> assign(List<String> childIds, String? servantId) async {
    try {
      await Db.client.rpc('assign_follow_servant',
          params: {'p_child_ids': childIds, 'p_servant_id': servantId});
    } catch (e) {
      throw AppFailure.from(e);
    }
  }

  /// Who would get each unassigned child; nothing is saved.
  Future<List<FollowMove>> previewSplit(String classId) async {
    try {
      final data = await Db.client
          .rpc('preview_follow_split', params: {'p_class_id': classId});
      return rows(data).map(FollowMove.fromMap).toList();
    } catch (e) {
      throw AppFailure.from(e);
    }
  }
}
