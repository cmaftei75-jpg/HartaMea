import 'package:flutter/material.dart';

import '../core/config.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../services/cloud.dart';
import '../widgets/map_pins.dart';

/// Chat de grup sau unu la unu.
class ChatScreen extends StatefulWidget {
  final String chat;
  final String title;
  final String? otherUid;
  const ChatScreen({super.key, required this.chat, required this.title, this.otherUid});

  static Future<void> open(BuildContext context, {required String chat, required String title, String? otherUid}) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(chat: chat, title: title, otherUid: otherUid)));

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    Cloud.i.markRead(widget.chat);
    Cloud.i.addListener(_onCloud);
  }

  @override
  void dispose() {
    Cloud.i.removeListener(_onCloud);
    Cloud.i.markRead(widget.chat);
    super.dispose();
  }

  void _onCloud() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  Future<void> _send([String? text]) async {
    final t = text ?? _ctrl.text;
    if (t.trim().isEmpty) return;
    _ctrl.clear();
    await Cloud.i.send(widget.chat, t);
  }

  @override
  Widget build(BuildContext context) {
    final msgs = Cloud.i.thread(widget.chat).reversed.toList();
    const quick = ['Sunt pe drum', 'Ajung în 10 min', 'Mă poți lua?', 'Am loc în mașină', 'Ok, mulțumesc'];
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Initials(name: widget.title, color: widget.otherUid == null ? HM.signal : HM.crew, size: 36),
          const SizedBox(width: 12),
          Expanded(child: Text(widget.title, overflow: TextOverflow.ellipsis)),
        ]),
        actions: [
          if (widget.otherUid != null)
            IconButton(
              tooltip: 'Clopoțel',
              icon: const Icon(Icons.notifications_active_rounded, color: HM.jam),
              onPressed: () async {
                await Cloud.i.ring(widget.otherUid!);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('L-ai strigat pe ${widget.title}.')));
                }
              },
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: msgs.isEmpty
              ? const Center(child: Text('Niciun mesaj încă. Scrie primul!', style: TextStyle(color: HM.textDim)))
              : ListView.builder(
                  controller: _scroll,
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: msgs.length,
                  itemBuilder: (_, k) => _Bubble(m: msgs[k], mine: msgs[k].from == Cloud.i.uid, showName: widget.otherUid == null),
                ),
        ),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: quick.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (_, k) => ActionChip(
              label: Text(quick[k]),
              onPressed: () => _send(quick[k]),
              backgroundColor: HM.surfaceHigh,
              side: const BorderSide(color: HM.line),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(hintText: 'Mesaj…'),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _send,
                icon: const Icon(Icons.send_rounded),
                style: IconButton.styleFrom(backgroundColor: HM.signal, foregroundColor: Colors.black, minimumSize: const Size(50, 50)),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Bubble extends StatelessWidget {
  final ChatMessage m;
  final bool mine;
  final bool showName;
  const _Bubble({required this.m, required this.mine, required this.showName});
  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.76),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(13, 9, 13, 7),
        decoration: BoxDecoration(
          color: mine ? HM.signal : HM.surfaceHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 5),
            bottomRight: Radius.circular(mine ? 5 : 18),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (showName && !mine)
            Text(m.fromName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: HM.crew)),
          Text(m.text, style: TextStyle(color: mine ? Colors.black : HM.text, fontSize: 15)),
          const SizedBox(height: 2),
          Text(fmtClock(m.at), style: TextStyle(fontSize: 10.5, color: mine ? Colors.black54 : HM.textDim)),
        ]),
      ),
    );
  }
}

String myName() => AppConfig.driverName;
