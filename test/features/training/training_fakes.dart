import 'dart:convert';
import 'dart:io';

import 'package:bbb_genclik_kulubu_app/core/network/api_result.dart';
import 'package:bbb_genclik_kulubu_app/core/network/dio_client.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/athlete_dues.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_approval.dart';
import 'package:bbb_genclik_kulubu_app/data/models/training/training_branch.dart';
import 'package:bbb_genclik_kulubu_app/data/repositories/training_repository.dart';
import 'package:bbb_genclik_kulubu_app/data/services/live/mappers/training_mappers.dart';

Object? _data(String name) => (jsonDecode(File('assets/mock/$name').readAsStringSync()) as Map)['data'];

/// Örnek veriyle branş ve aidat deposu; yanıtlar testte değiştirilebilir. Varsayılanı boş: ne branş ne sporcu kaydı ne
/// onay bekleyen kayıt. Kabul/ret çağrıları [accepted] / [rejected]'a yazılır; başarılı kabul/ret kaydı bekleyenlerden
/// düşürür (site E2E taklidi gibi).
class FakeTrainingRepository implements TrainingRepository {
  FakeTrainingRepository();

  factory FakeTrainingRepository.sample() => FakeTrainingRepository()
    ..branchList = Success(Json.list(_data('training.branches.json'), TrainingMappers.branch))
    ..detail = Success(TrainingMappers.detail(Json.map(_data('training.branches._.json'))))
    ..athletes = Success(Json.list(_data('users.me.dues.json'), TrainingMappers.athlete))
    ..payments = Success(Json.list(_data('users.me.dues.payments.json'), TrainingMappers.payment));

  ApiResult<List<TrainingBranch>> branchList = const Success([]);
  ApiResult<TrainingBranchDetail> detail = const Success(TrainingBranchDetail(branch: TrainingBranch(name: 'Yüzme', slug: 'yuzme')));
  ApiResult<List<AthleteDues>> athletes = const Success([]);
  ApiResult<List<DuesPayment>> payments = const Success([]);
  ApiResult<List<TrainingApproval>> approvalList = const Success([]);
  ApiResult<void> acceptResult = const Success(null);
  ApiResult<void> rejectResult = const Success(null);
  final accepted = <String>[], rejected = <String>[];
  int approvalsCalls = 0;

  @override
  Future<ApiResult<List<TrainingBranch>>> branches() async => branchList;
  @override
  Future<ApiResult<TrainingBranchDetail>> branch(String slug) async => detail;
  @override
  Future<ApiResult<List<AthleteDues>>> dues() async => athletes;
  @override
  Future<ApiResult<List<DuesPayment>>> duesPayments() async => payments;
  @override
  Future<ApiResult<List<TrainingApproval>>> approvals() async {
    approvalsCalls++;
    return approvalList;
  }

  @override
  Future<ApiResult<void>> acceptApproval(String athleteId) async {
    accepted.add(athleteId);
    if (acceptResult is Success) _drop(athleteId);
    return acceptResult;
  }

  @override
  Future<ApiResult<void>> rejectApproval(String athleteId) async {
    rejected.add(athleteId);
    if (rejectResult is Success) _drop(athleteId);
    return rejectResult;
  }

  void _drop(String athleteId) {
    if (approvalList case Success(:final data)) approvalList = Success([for (final a in data) if (a.athleteId != athleteId) a]);
  }
}
