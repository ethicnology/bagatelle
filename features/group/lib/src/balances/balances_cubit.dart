import 'package:bloc/bloc.dart';
import 'package:ledger/ledger.dart';
import 'package:primitives/primitives.dart';

final class BalancesCubit extends Cubit<Pocket> {
  BalancesCubit(super.initialState);

  void select(Pocket pocket) => emit(pocket);

  List<BalanceLine> explain(GroupProjection projection, MemberId member) =>
      projection.explainMemberBalance(member, state);
}
