import 'package:core_model/core_model.dart';
import 'package:fetchbox/design/components.dart';
import 'package:fetchbox/design/tokens.dart';
import 'package:fetchbox/features/builder/fields.dart';
import 'package:fetchbox/features/builder/request_editor_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

enum BuilderTab {
  params('Params'),
  headers('Headers'),
  body('Body'),
  auth('Auth');

  const BuilderTab(this.label);
  final String label;
}

/// Swipe between Params, Headers, Body and Auth.
class BuilderTabViews extends StatelessWidget {
  const BuilderTabViews({required this.controller, super.key});
  final TabController controller;

  @override
  Widget build(BuildContext context) =>
      TabBarView(controller: controller, children: const [_ParamsTab(), _HeadersTab(), _BodyTab(), _AuthTab()]);
}

class _TabScroll extends StatelessWidget {
  const _TabScroll({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => ListView(
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.fromLTRB(Space.s, Space.l, Space.s, 120),
    children: children,
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.s + 2, Space.s, Space.s, 0),
    child: Text(text, style: context.text.bodySmall?.copyWith(color: context.fb.textTertiary, height: 1.4)),
  );
}

class _ParamsTab extends StatelessWidget {
  const _ParamsTab();
  @override
  Widget build(BuildContext context) {
    final params = context.select<RequestEditorCubit, List<KeyValue>>((e) => e.state.draft.params);
    return _TabScroll(
      children: [
        KeyValueEditor(
          items: params,
          keyHint: 'param',
          onChanged: context.read<RequestEditorCubit>().setParams,
          footer: const _Hint('Params stay in sync with the URL. Unchecked rows are kept here but not sent.'),
        ),
      ],
    );
  }
}

class _HeadersTab extends StatelessWidget {
  const _HeadersTab();
  @override
  Widget build(BuildContext context) {
    final headers = context.select<RequestEditorCubit, List<KeyValue>>((e) => e.state.draft.headers);
    final body = context.select<RequestEditorCubit, RequestBody>((e) => e.state.draft.body);
    final implied = body.impliedContentType;
    return _TabScroll(
      children: [
        KeyValueEditor(
          items: headers,
          keyHint: 'Header',
          onChanged: context.read<RequestEditorCubit>().setHeaders,
          footer:
              implied == null || headers.any((h) => h.key.toLowerCase() == 'content-type')
                  ? null
                  : _Hint('Content-Type: $implied is added from the body.'),
        ),
      ],
    );
  }
}

class _BodyTab extends StatelessWidget {
  const _BodyTab();

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    final editor = context.read<RequestEditorCubit>();
    final body = context.select<RequestEditorCubit, RequestBody>((e) => e.state.draft.body);
    final method = context.select<RequestEditorCubit, HttpMethod>((e) => e.state.draft.method);
    final jsonError = context.select<RequestEditorCubit, String?>((e) => e.state.jsonError);

    void switchKind(BodyKind k) {
      final text = switch (body) {
        JsonBody(:final text) || RawBody(:final text) => text,
        _ => '',
      };
      final fields = switch (body) {
        UrlEncodedBody(:final fields) || FormDataBody(:final fields) => fields,
        _ => const <KeyValue>[],
      };
      editor.setBody(switch (k) {
        BodyKind.none => const NoBody(),
        BodyKind.json => JsonBody(text),
        BodyKind.raw => RawBody(text),
        BodyKind.urlEncoded => UrlEncodedBody(fields),
        BodyKind.formData => FormDataBody(fields),
      });
    }

    return _TabScroll(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s),
          child: SlidingSegmented<BodyKind>(
            values: BodyKind.values,
            selected: body.kind,
            compact: true,
            label:
                (k) => switch (k) {
                  BodyKind.none => 'None',
                  BodyKind.json => 'JSON',
                  BodyKind.formData => 'Form',
                  BodyKind.urlEncoded => 'URL-enc',
                  BodyKind.raw => 'Raw',
                },
            onChanged: switchKind,
          ),
        ),
        if (!method.allowsBody && body is! NoBody)
          _Hint('${method.label} requests usually have no body. Some servers ignore it.'),
        const SizedBox(height: Space.m),
        AnimatedSwitcher(
          duration: context.motion(Motion.base),
          child: KeyedSubtree(
            key: ValueKey(body.kind),
            child: switch (body) {
              NoBody() => Padding(
                padding: const EdgeInsets.only(top: Space.xl),
                child: Center(child: Text('This request has no body', style: context.text.bodySmall)),
              ),
              JsonBody(:final text) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _CodeField(
                      value: text,
                      hint: '{\n  "key": "value"\n}',
                      error: jsonError != null,
                      onChanged: (v) => editor.setBody(JsonBody(v)),
                    ),
                    AnimatedSize(
                      duration: context.motion(Motion.base),
                      curve: Motion.ease,
                      alignment: Alignment.topLeft,
                      child:
                          jsonError == null
                              ? const SizedBox(width: double.infinity)
                              : Padding(
                                padding: const EdgeInsets.only(top: Space.s, left: Space.xs),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.error_outline_rounded, size: 15, color: c.red),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        jsonError,
                                        style: TextStyle(color: c.red, fontSize: 12.5, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: c.accent),
                        onPressed:
                            jsonError != null || text.trim().isEmpty
                                ? null
                                : () {
                                  if (editor.formatJson()) Haptics.selection();
                                },
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                        label: const Text('Format', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
              RawBody(:final text, :final contentType) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.s),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    VarField(
                      value: contentType,
                      hint: 'Content-Type',
                      onChanged: (v) => editor.setBody(RawBody(text, contentType: v)),
                    ),
                    const SizedBox(height: Space.s),
                    _CodeField(
                      value: text,
                      hint: 'Body',
                      onChanged: (v) => editor.setBody(RawBody(v, contentType: contentType)),
                    ),
                  ],
                ),
              ),
              UrlEncodedBody(:final fields) => KeyValueEditor(
                items: fields,
                keyHint: 'field',
                onChanged: (f) => editor.setBody(UrlEncodedBody(f)),
              ),
              FormDataBody(:final fields) => KeyValueEditor(
                items: fields,
                keyHint: 'field',
                onChanged: (f) => editor.setBody(FormDataBody(f)),
                footer: const _Hint('Sent as multipart/form-data.'),
              ),
            },
          ),
        ),
      ],
    );
  }
}

class _CodeField extends StatelessWidget {
  const _CodeField({required this.value, required this.onChanged, this.hint, this.error = false});
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final c = context.fb;
    return VarField(
      value: value,
      onChanged: onChanged,
      minLines: 9,
      maxLines: null,
      style: Mono.style(size: 13.5, color: c.text, height: 1.5),
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.all(Space.m),
        enabledBorder:
            error
                ? OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.m),
                  borderSide: BorderSide(color: c.red, width: 1.2),
                )
                : null,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(Radii.m),
          borderSide: BorderSide(color: error ? c.red : c.accent, width: 1.2),
        ),
      ),
    );
  }
}

class _AuthTab extends StatelessWidget {
  const _AuthTab();

  @override
  Widget build(BuildContext context) {
    final editor = context.read<RequestEditorCubit>();
    final auth = context.select<RequestEditorCubit, Auth>((e) => e.state.draft.auth);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(Space.s + 2, Space.l, 0, Space.s),
      child: Text(t, style: context.text.titleSmall),
    );

    return _TabScroll(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s),
          child: SlidingSegmented<AuthKind>(
            values: AuthKind.values,
            selected: auth.kind,
            compact: true,
            label: (k) => k.label,
            onChanged:
                (k) => editor.setAuth(switch (k) {
                  AuthKind.none => const NoAuth(),
                  AuthKind.bearer => const BearerAuth(''),
                  AuthKind.basic => const BasicAuth('', ''),
                  AuthKind.apiKey => const ApiKeyAuth('X-API-Key', ''),
                }),
          ),
        ),
        AnimatedSwitcher(
          duration: context.motion(Motion.base),
          child: KeyedSubtree(
            key: ValueKey(auth.kind),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s),
              child: switch (auth) {
                NoAuth() => const _Hint('No authentication. Tip: keep tokens in a secret variable like {{token}}.'),
                BearerAuth(:final token) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label('Token'),
                    VarField(value: token, hint: '{{token}}', onChanged: (v) => editor.setAuth(BearerAuth(v))),
                    const _Hint('Sent as Authorization: Bearer <token>'),
                  ],
                ),
                BasicAuth(:final username, :final password) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label('Username'),
                    VarField(
                      value: username,
                      hint: 'username',
                      onChanged: (v) => editor.setAuth(BasicAuth(v, password)),
                    ),
                    label('Password'),
                    VarField(
                      value: password,
                      hint: 'password',
                      obscure: !password.contains('{{'),
                      onChanged: (v) => editor.setAuth(BasicAuth(username, v)),
                    ),
                  ],
                ),
                ApiKeyAuth(:final header, :final value) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    label('Header'),
                    VarField(value: header, hint: 'X-API-Key', onChanged: (v) => editor.setAuth(ApiKeyAuth(v, value))),
                    label('Value'),
                    VarField(value: value, hint: '{{apiKey}}', onChanged: (v) => editor.setAuth(ApiKeyAuth(header, v))),
                  ],
                ),
              },
            ),
          ),
        ),
      ],
    );
  }
}
