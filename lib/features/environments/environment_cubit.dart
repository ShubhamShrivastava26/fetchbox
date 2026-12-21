import 'dart:async';

import 'package:core_engine/core_engine.dart';
import 'package:core_model/core_model.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

final class EnvironmentState {
  const EnvironmentState({this.environments = const [], this.activeId, this.loaded = false});

  final List<Environment> environments;
  final String? activeId;
  final bool loaded;

  Environment? get globals => environments.where((e) => e.isGlobal).firstOrNull;
  List<Environment> get userEnvironments => environments.where((e) => !e.isGlobal).toList();

  Environment? get active => activeId == null ? null : environments.where((e) => e.id == activeId).firstOrNull;

  /// Active environment first, then globals.
  VariableResolver get resolver =>
      VariableResolver([if (active != null) active!.asMap, if (globals != null) globals!.asMap]);

  Set<String> get secretKeys => {...?active?.secretKeys, ...?globals?.secretKeys};

  /// Every variable name in scope, for autocomplete.
  List<String> get variableNames => {...?active?.asMap.keys, ...?globals?.asMap.keys}.toList()..sort();

  EnvironmentState copyWith({List<Environment>? environments, String? Function()? activeId, bool? loaded}) =>
      EnvironmentState(
        environments: environments ?? this.environments,
        activeId: activeId != null ? activeId() : this.activeId,
        loaded: loaded ?? this.loaded,
      );
}

/// Holds the active environment and its variables; read by the resolver.
class EnvironmentCubit extends Cubit<EnvironmentState> {
  EnvironmentCubit(this._repo, this._settings) : super(EnvironmentState(activeId: _settings.activeEnvironmentId)) {
    _sub = _repo.watchEnvironments().listen((envs) {
      var active = state.activeId;
      if (active != null && !envs.any((e) => e.id == active)) active = null;
      // First launch: pick the first environment so samples resolve.
      if (!state.loaded && active == null && _settings.activeEnvironmentId == null) {
        active = envs.where((e) => !e.isGlobal).firstOrNull?.id;
        _settings.setActiveEnvironmentId(active);
      }
      emit(state.copyWith(environments: envs, activeId: () => active, loaded: true));
    });
  }

  final FetchboxRepository _repo;
  final SettingsStore _settings;
  late final StreamSubscription<List<Environment>> _sub;

  void activate(String? id) {
    emit(state.copyWith(activeId: () => id));
    _settings.setActiveEnvironmentId(id ?? '');
  }

  Future<Environment> create(String name) async {
    final env = await _repo.createEnvironment(name);
    activate(env.id);
    return env;
  }

  Future<void> rename(String id, String name) => _repo.renameEnvironment(id, name);

  Future<void> delete(String id) async {
    if (state.activeId == id) activate(null);
    await _repo.deleteEnvironment(id);
  }

  Future<void> upsertVariable(String envId, Variable v, int order) => _repo.upsertVariable(envId, v, sortOrder: order);

  Future<void> deleteVariable(String id) => _repo.deleteVariable(id);

  @override
  Future<void> close() async {
    await _sub.cancel();
    return super.close();
  }
}
