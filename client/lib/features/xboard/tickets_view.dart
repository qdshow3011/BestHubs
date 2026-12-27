import 'dart:async';

import 'package:shtong/common/common.dart';
import 'package:shtong/features/form/form.dart';
import 'package:shtong/state.dart';
import 'package:shtong/ui/icons/icons.dart';
import 'package:shtong/ui/ui.dart';
import 'package:shtong/widgets/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';
import 'state.dart';

/// 工单/联系客服: submit a ticket, list mine, read the support
/// replies in the detail and follow up (追问) there.
class XboardTicketsView extends ConsumerStatefulWidget {
  const XboardTicketsView({super.key});

  @override
  ConsumerState<XboardTicketsView> createState() => _XboardTicketsViewState();
}

class _XboardTicketsViewState extends ConsumerState<XboardTicketsView> {
  @override
  void initState() {
    super.initState();
    unawaited(
      ref
          .read(xboardProvider.notifier)
          .refreshTickets()
          .catchError((Object _) {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(xboardProvider);
    final appLocalizations = context.appLocalizations;
    return Scaffold(
      title: appLocalizations.xboardTickets,
      iconActions: [
        IconButtonData(
          glyph: AppGlyphs.add,
          tooltip: appLocalizations.xboardTicketNew,
          onPressed: () {
            BaseNavigator.push(context, const XboardNewTicketView());
          },
        ),
        IconButtonData(
          glyph: AppGlyphs.refresh,
          tooltip: appLocalizations.xboardRefresh,
          isLoading: state.busy,
          onPressed: () {
            unawaited(
              globalState.safeRun(
                () => ref.read(xboardProvider.notifier).refreshTickets(),
                silence: false,
                title: appLocalizations.xboardTickets,
              ),
            );
          },
        ),
      ],
      body: NullStatusSwitcher(
        isLoading: state.tickets.isEmpty && state.busy,
        child: ListView(
          padding: context.listInsets.page().copyWith(
            top: context.sectionsTopPadding,
            bottom: 20 + context.bottomInset,
          ),
          children: [
            generateSection(
              items: [
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.add),
                  title: Text(appLocalizations.xboardTicketNew),
                  subtitle: Text(localizeZh('连接、充值、账号等问题，提交后客服在工单里回复')),
                  onPressed: () {
                    BaseNavigator.push(context, const XboardNewTicketView());
                  },
                ),
              ],
            ),
            generateSection(
              title: localizeZh('我的工单'),
              items: [
                if (state.tickets.isEmpty && !state.busy)
                  DecorationListItem(
                    title: Text(appLocalizations.xboardTicketEmpty),
                  ),
                for (final ticket in state.tickets)
                  DecorationListItem(
                    leading: GlyphIcon(
                      ticket.isClosed ? AppGlyphs.checkCircle : AppGlyphs.send,
                    ),
                    title: Text(ticket.subject),
                    subtitle: Text(
                      [
                        localizeZh(xboardTicketCategoryLabel(ticket.category)),
                        localizeZh(xboardTicketStatusLabel(ticket)),
                        if (ticket.createdAt > 0)
                          DateTime.fromMillisecondsSinceEpoch(
                            ticket.createdAt * 1000,
                          ).show,
                      ].join(' · '),
                    ),
                    onPressed: () {
                      BaseNavigator.push(
                        context,
                        XboardTicketDetailView(ticket: ticket),
                      );
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class XboardTicketDetailView extends ConsumerStatefulWidget {
  const XboardTicketDetailView({super.key, required this.ticket});

  final XboardTicket ticket;

  @override
  ConsumerState<XboardTicketDetailView> createState() =>
      _XboardTicketDetailViewState();
}

class _XboardTicketDetailViewState
    extends ConsumerState<XboardTicketDetailView> {
  late final TextEditingController _replyController;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _replyController = TextEditingController();
    unawaited(
      ref
          .read(xboardProvider.notifier)
          .refreshTicketDetail(widget.ticket.id)
          .catchError((Object _) => widget.ticket),
    );
  }

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  Future<void> _reply() async {
    final message = _replyController.text.trim();
    if (message.isEmpty) return;
    setState(() => _saving = true);
    try {
      await ref
          .read(xboardProvider.notifier)
          .replyTicket(widget.ticket.id, message);
      _replyController.clear();
    } catch (e) {
      if (mounted) {
        await dialogs.showAlert(
          title: context.appLocalizations.tip,
          message: TextSpan(
            text: userFacingErrorMessage(e, context.appLocalizations),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    final state = ref.watch(xboardProvider);
    final ticket = state.tickets.firstWhere(
      (item) => item.id == widget.ticket.id,
      orElse: () => widget.ticket,
    );
    return Scaffold(
      title: ticket.subject,
      isLoading: _saving,
      body: ListView(
        padding: context.listInsets.page().copyWith(
          top: context.sectionsTopPadding,
          bottom: 20 + context.bottomInset,
        ),
        children: [
          generateSection(
            items: [
              DecorationListItem(
                leading: const GlyphIcon(AppGlyphs.info),
                title: Text(
                  [
                    localizeZh(xboardTicketCategoryLabel(ticket.category)),
                    localizeZh(xboardTicketStatusLabel(ticket)),
                  ].join(' · '),
                ),
                subtitle: ticket.createdAt > 0
                    ? Text(
                        DateTime.fromMillisecondsSinceEpoch(
                          ticket.createdAt * 1000,
                        ).show,
                      )
                    : null,
              ),
              for (final message in ticket.messages)
                DecorationListItem(
                  leading: GlyphIcon(
                    message.isMe ? AppGlyphs.account : AppGlyphs.send,
                  ),
                  title: Text(
                    message.isMe
                        ? appLocalizations.xboardYou
                        : appLocalizations.xboardAdmin,
                  ),
                  subtitle: Text(
                    [
                      message.message,
                      if (message.createdAt > 0)
                        DateTime.fromMillisecondsSinceEpoch(
                          message.createdAt * 1000,
                        ).show,
                    ].join('\n'),
                  ),
                ),
              if (!ticket.isClosed) ...[
                FormRow(
                  title: localizeZh('追问'),
                  trailing: FormRowTextField(
                    controller: _replyController,
                    hintText: appLocalizations.xboardTicketMessage,
                    keyboardType: TextInputType.multiline,
                    textInputAction: TextInputAction.send,
                    onFieldSubmitted: (_) => _reply(),
                  ),
                ),
                DecorationListItem(
                  leading: const GlyphIcon(AppGlyphs.send),
                  title: Text(appLocalizations.xboardSend),
                  onPressed: _saving ? null : _reply,
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class XboardNewTicketView extends ConsumerStatefulWidget {
  const XboardNewTicketView({super.key});

  @override
  ConsumerState<XboardNewTicketView> createState() =>
      _XboardNewTicketViewState();
}

class _XboardNewTicketViewState extends ConsumerState<XboardNewTicketView> {
  late final TextEditingController _subjectController;
  late final TextEditingController _messageController;
  var _category = xboardTicketCategories.first;
  var _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _subjectController = TextEditingController();
    _messageController = TextEditingController();
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final appLocalizations = context.appLocalizations;
    if (_subjectController.text.trim().isEmpty ||
        _messageController.text.trim().isEmpty) {
      setState(() => _error = appLocalizations.required);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(xboardProvider.notifier)
          .saveTicket(
            _subjectController.text.trim(),
            _category,
            _messageController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = userFacingErrorMessage(e, context.appLocalizations),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLocalizations = context.appLocalizations;
    return FormPage(
      title: appLocalizations.xboardTicketNew,
      onSave: _submit,
      saving: _saving,
      error: _error,
      children: [
        generateSection(
          items: [
            ListItem<String>.options(
              leading: const GlyphIcon(AppGlyphs.info),
              title: Text(localizeZh('分类')),
              options: xboardTicketCategories,
              value: _category,
              textBuilder: (category) =>
                  localizeZh(xboardTicketCategoryLabel(category)),
              onChanged: (category) {
                setState(() => _category = category);
              },
            ),
            FormRow(
              title: localizeZh('标题'),
              trailing: FormRowTextField(
                controller: _subjectController,
                hintText: appLocalizations.required,
                textInputAction: TextInputAction.next,
              ),
            ),
            FormRow(
              title: appLocalizations.xboardTicketMessage,
              trailing: FormRowTextField(
                controller: _messageController,
                hintText: appLocalizations.required,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
