import 'package:data/data.dart';
import 'package:fetchbox/app/theme_cubit.dart';
import 'package:fetchbox/design/theme.dart';
import 'package:fetchbox/features/environments/environment_cubit.dart';
import 'package:fetchbox/features/home/home_blocs.dart';
import 'package:fetchbox/features/home/home_page.dart';
import 'package:fetchbox/features/import/incoming.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class FetchboxApp extends StatelessWidget {
  const FetchboxApp({required this.data, required this.incoming, super.key});
  final DataLayer data;
  final Incoming incoming;

  @override
  Widget build(BuildContext context) {
    return MultiRepositoryProvider(
      providers: [RepositoryProvider.value(value: data), RepositoryProvider.value(value: incoming)],
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ThemeCubit(data.settings)),
          BlocProvider(create: (_) => EnvironmentCubit(data.repository, data.settings)),
          BlocProvider(create: (_) => CollectionsBloc(data.repository)..add(const CollectionsSubscribed())),
          BlocProvider(create: (_) => HistoryBloc(data.repository)..add(const HistorySubscribed())),
        ],
        child: BlocBuilder<ThemeCubit, ThemeMode>(
          builder:
              (context, mode) => MaterialApp(
                title: 'Fetchbox',
                debugShowCheckedModeBanner: false,
                theme: buildTheme(Brightness.light),
                darkTheme: buildTheme(Brightness.dark),
                themeMode: mode,
                themeAnimationDuration: const Duration(milliseconds: 220),
                // No screen has an AppBar, so set the status and navigation
                // bar icon colours here for every route.
                builder:
                    (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
                      value: Theme.of(context).appBarTheme.systemOverlayStyle!,
                      child: child!,
                    ),
                home: const HomePage(),
              ),
        ),
      ),
    );
  }
}
