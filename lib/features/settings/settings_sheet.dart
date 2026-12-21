import 'package:data/data.dart';
import 'package:fetchbox/app/theme_cubit.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/environments/environments_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

Future<void> showSettingsSheet(BuildContext context) {
  final theme = context.read<ThemeCubit>();
  final data = context.read<DataLayer>();
  return showFbSheet<void>(
    context,
    builder:
        (ctx) => BlocProvider.value(
          value: theme,
          child: BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (ctx, mode) {
              final c = ctx.fb;
              return SheetFrame(
                title: 'Settings',
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(Space.l + 4, Space.s, Space.l + 4, Space.l),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Appearance', style: ctx.text.titleSmall),
                        const SizedBox(height: Space.s),
                        SlidingSegmented<ThemeMode>(
                          values: const [ThemeMode.system, ThemeMode.light, ThemeMode.dark],
                          selected: mode,
                          label:
                              (m) => switch (m) {
                                ThemeMode.system => 'System',
                                ThemeMode.light => 'Light',
                                ThemeMode.dark => 'Dark',
                              },
                          onChanged: theme.set,
                        ),
                        const SizedBox(height: Space.xl),
                        Text('Data', style: ctx.text.titleSmall),
                        const SizedBox(height: Space.xs),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.history_toggle_off_rounded, color: c.red),
                          title: Text('Clear history', style: TextStyle(color: c.red, fontWeight: FontWeight.w500)),
                          subtitle: const Text('Removes past responses stored on this device'),
                          onTap: () async {
                            final ok = await confirm(
                              ctx,
                              title: 'Clear all history?',
                              message: 'Responses stored on this device are deleted. Saved requests stay.',
                              action: 'Clear',
                            );
                            if (!ok) return;
                            await data.repository.clearHistory();
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                              toast(context, 'History cleared', icon: Icons.check_rounded);
                            }
                          },
                        ),
                        const SizedBox(height: Space.l),
                        Container(
                          padding: const EdgeInsets.all(Space.m + 2),
                          decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(Radii.l)),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: c.accent,
                                  borderRadius: BorderRadius.circular(Radii.m - 2),
                                ),
                                child: Icon(Icons.bolt_rounded, color: c.onAccent),
                              ),
                              const SizedBox(width: Space.m),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Fetchbox 1.0', style: ctx.text.titleMedium),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Light, offline, no account. No analytics, and no network calls except the ones you send.',
                                      style: ctx.text.bodySmall?.copyWith(height: 1.4),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
  );
}
