import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() => runApp(const MaterialApp(home: EventsPage()));

class Event {
  final List<AssetEntity> assets;
  Event(this.assets);
  String get key => assets.last.id;
  DateTime get start => assets.last.createDateTime;
  DateTime get end => assets.first.createDateTime;
}

String fmt(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

class EventsPage extends StatefulWidget {
  const EventsPage({super.key});
  @override
  State<EventsPage> createState() => _EventsPageState();
}

class _EventsPageState extends State<EventsPage> {
  List<Event> events = [];
  Map<String, String> names = {};
  String status = 'Lade …';
  late SharedPreferences prefs;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    prefs = await SharedPreferences.getInstance();
    final perm = await PhotoManager.requestPermissionExtend();
    if (!perm.hasAccess) {
      setState(() => status = 'Kein Zugriff auf Fotos. Bitte in den Einstellungen erlauben.');
      return;
    }
    final paths = await PhotoManager.getAssetPathList(onlyAll: true);
    final all = paths.first;
    final count = await all.assetCountAsync;
    final assets = await all.getAssetListRange(start: 0, end: count);
    assets.sort((a, b) => b.createDateTime.compareTo(a.createDateTime));
    final list = <Event>[];
    List<AssetEntity> cur = [];
    for (final a in assets) {
      if (cur.isNotEmpty &&
          cur.last.createDateTime.difference(a.createDateTime).inHours > 24) {
        list.add(Event(cur));
        cur = [];
      }
      cur.add(a);
    }
    if (cur.isNotEmpty) list.add(Event(cur));
    setState(() {
      events = list;
      names = {for (final e in list) e.key: prefs.getString('name_${e.key}') ?? ''};
      status = list.isEmpty ? 'Keine Fotos gefunden.' : '';
    });
  }

  String title(Event e) {
    final n = names[e.key] ?? '';
    if (n.isNotEmpty) return n;
    final s = fmt(e.start), t = fmt(e.end);
    return s == t ? s : '$s – $t';
  }

  Future<void> rename(Event e) async {
    final c = TextEditingController(text: names[e.key] ?? '');
    final r = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
              title: const Text('Ereignis umbenennen'),
              content: TextField(controller: c, autofocus: true),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Abbrechen')),
                TextButton(
                    onPressed: () => Navigator.pop(context, c.text.trim()),
                    child: const Text('OK')),
              ],
            ));
    if (r == null) return;
    await prefs.setString('name_${e.key}', r);
    setState(() => names[e.key] = r);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ereignisse')),
      body: events.isEmpty
          ? Center(child: Text(status))
          : ListView.builder(
              itemCount: events.length,
              itemBuilder: (_, i) {
                final e = events[i];
                return ListTile(
                  leading: SizedBox(width: 56, height: 56, child: Thumb(e.assets.first)),
                  title: Text(title(e)),
                  subtitle: Text('${e.assets.length} Dateien'),
                  trailing: IconButton(
                      icon: const Icon(Icons.edit), onPressed: () => rename(e)),
                  onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => EventPage(title(e), e))),
                );
              }),
    );
  }
}

class Thumb extends StatelessWidget {
  final AssetEntity a;
  const Thumb(this.a, {super.key});
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List?>(
        future: a.thumbnailDataWithSize(const ThumbnailSize(200, 200)),
        builder: (_, s) => s.data == null
            ? Container(color: Colors.black12)
            : Image.memory(s.data!, fit: BoxFit.cover),
      );
}

class EventPage extends StatelessWidget {
  final String name;
  final Event e;
  const EventPage(this.name, this.e, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(name)),
        body: GridView.builder(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3, mainAxisSpacing: 2, crossAxisSpacing: 2),
          itemCount: e.assets.length,
          itemBuilder: (_, i) {
            final a = e.assets[i];
            return Stack(fit: StackFit.expand, children: [
              Thumb(a),
              if (a.type == AssetType.video)
                const Positioned(
                    right: 4,
                    bottom: 4,
                    child: Icon(Icons.videocam, color: Colors.white)),
            ]);
          },
        ),
      );
}
