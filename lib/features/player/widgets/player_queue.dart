part of '../player_screen.dart';

extension _PlayerQueue on _PlayerScreenState {
  void _showQueue(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.palette.surface,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          minChildSize: 0.4,
          maxChildSize: 0.95,
          builder: (context, scroll) {
            return ListenableBuilder(
              listenable: Listenable.merge([pb.queue, pb.index, pb.repeat]),
              builder: (context, _) {
                final q = pb.queue.value;
                return Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.palette.outline,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Cola',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          // Pogo: que tus amigos agreguen canciones con un QR.
                          IconButton(
                            tooltip: 'Pogo: escuchar en grupo',
                            icon: const Icon(Icons.groups_rounded),
                            onPressed: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                    builder: (_) => const PogoScreen())),
                          ),
                          IconButton(
                            tooltip: 'Aleatorio en lo que sigue',
                            icon: const Icon(Icons.shuffle_rounded),
                            onPressed: () =>
                                PlaybackService.instance.queueShuffle(),
                          ),
                          IconButton(
                            tooltip: pb.repeat.value == 0
                                ? 'Repetir: no'
                                : pb.repeat.value == 1
                                    ? 'Repetir la lista'
                                    : 'Repetir esta canción',
                            color: pb.repeat.value == 0
                                ? context.palette.textDim
                                : context.palette.amber,
                            icon: Icon(pb.repeat.value == 2
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded),
                            onPressed: () => PlaybackService.instance
                                .setRepeat((pb.repeat.value + 1) % 3),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: q.isEmpty
                          ? Center(
                              child: Text(
                                'La cola está vacía',
                                style: TextStyle(color: context.palette.textDim),
                              ),
                            )
                          : _queueBody(sheetContext, scroll, q),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  /// Cola en tres partes: «Sonando ahora», «A continuación» (se puede
  /// mover y quitar) y «Ya sonaron» (plegada, en gris).
  Widget _queueBody(BuildContext sheetContext, ScrollController scroll, List<Song> q) {
    final cur = (pb.index.value ?? -1).clamp(-1, q.length - 1);
    final next = cur + 1;
    final upcoming = q.length - next;
    void playAt(int i) {
      PlaybackService.instance.playQueue(List<Song>.of(q), i);
      Navigator.of(sheetContext).pop();
    }

    Widget head(String t, {String? hint}) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.look.title(t),
                  style: TextStyle(
                      fontSize: AppType.label,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: context.palette.amber)),
              if (hint != null)
                Text(hint,
                    style: TextStyle(
                        fontSize: AppType.caption, color: context.palette.textFaint)),
            ],
          ),
        );

    return CustomScrollView(
      controller: scroll,
      slivers: [
        if (cur >= 0) ...[
          SliverToBoxAdapter(child: head('Sonando ahora')),
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: context.palette.surfaceHigh,
                borderRadius: BorderRadius.circular(context.look.r(AppRadius.md)),
                border: Border.all(color: context.palette.red.withValues(alpha: 0.5)),
              ),
              child: MusicCard(song: q[cur], actions: false, onTap: () => Navigator.of(sheetContext).pop()),
            ),
          ),
        ],
        SliverToBoxAdapter(
          child: head(
              upcoming > 0 ? 'A continuación · $upcoming' : 'A continuación',
              hint: upcoming > 1
                  ? 'Mantén pulsada una fila para moverla · desliza para quitarla'
                  : null),
        ),
        if (upcoming == 0)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Text(
                pb.repeat.value == 1
                    ? 'Al terminar, vuelve a empezar la lista.'
                    : AutoContinue.on.value
                        ? 'Al terminar, sigo con música parecida.'
                        : 'No hay más canciones después de esta.',
                style: TextStyle(color: context.palette.textDim),
              ),
            ),
          )
        else
          SliverReorderableList(
            itemCount: upcoming,
            // onReorderItem ya da el destino final (b sin corregir).
            onReorderItem: (a, b) => PlaybackService.instance
                .queueMove(next + a, next + (b > a ? b + 1 : b)),
            itemBuilder: (context, j) {
              final i = next + j;
              final k = ValueKey<String>('$i|${q[i].videoId}|${q[i].title}');
              return ReorderableDelayedDragStartListener(
                key: k,
                index: j,
                child: Dismissible(
                  key: ValueKey<String>('d$k'),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) => PlaybackService.instance.queueRemove(i),
                  background: Container(
                    color: context.palette.red.withValues(alpha: 0.33),
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 24),
                    child: const Icon(Icons.delete_outline_rounded),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: MusicCard(song: q[i], actions: false, onTap: () => playAt(i)),
                  ),
                ),
              );
            },
          ),
        if (cur > 0)
          SliverToBoxAdapter(
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text('Ya sonaron · $cur',
                    style: TextStyle(
                        fontSize: AppType.label,
                        fontWeight: FontWeight.w700,
                        color: context.palette.textDim)),
                children: [
                  for (var i = cur - 1; i >= 0; i--)
                    Opacity(
                      opacity: 0.6,
                      child: MusicCard(song: q[i], actions: false, onTap: () => playAt(i)),
                    ),
                ],
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ],
    );
  }
}
