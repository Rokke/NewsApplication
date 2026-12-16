import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:news_common/tweet_encode.dart';
import 'package:rss_feed_reader/database/database.dart';
import 'package:rss_feed_reader/providers/tweet_list.dart';
import 'package:rss_feed_reader/utils/ui_log.dart';

class TwitterUserWidget extends ConsumerWidget {
  const TwitterUserWidget({super.key});
  // void _editTweetUser(BuildContext context, int index, TweetListHeader tweetHead) {
  //   debugPrint('_editTweetUser($index)');
  // }
  void _deleteTweetUser(BuildContext context, WidgetRef ref, int index, TweetListHeader tweetHead) {
    debugPrint('_deleteTweetUser($index)');
    final removeItem = _createListItem(context, ref, tweetHead, index);
    tweetHead.tweetUserKey.currentState?.removeItem(index, (context, animation) => SizeTransition(sizeFactor: animation, child: removeItem));
    final db = ref.read(rssDatabase);

    (db.delete(db.tweetUser)..where((tbl) => tbl.id.equals(tweetHead.tweetUsers[index].id!))).go();
    tweetHead.tweetUsers.removeAt(index);
  }

  static Widget tweetUserContainer(BuildContext context, TweetUserEncode tweetUser, {Function()? onRefresh, Function()? onDelete, Function()? onEdit}) => Container(
        margin: const EdgeInsets.symmetric(vertical: 1),
        padding: const EdgeInsets.only(left: 2),
        decoration: BoxDecoration(
          border: Border.all(width: 2),
          borderRadius: BorderRadius.circular(5),
          color: const Color(0xE0311B92),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(color: const Color(0x8F5E35B1), child: Center(child: Text('${tweetUser.name}(${tweetUser.username})', style: Theme.of(context).textTheme.titleSmall))),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                if (onRefresh != null) IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh)),
                Flexible(
                  child: Text(
                    tweetUser.name,
                    style: Theme.of(context).textTheme.bodySmall,
                    // linkStyle: Theme.of(context).textTheme.caption!.copyWith(color: Colors.red),
                    // style: Theme.of(context).textTheme.caption!.copyWith(color: Colors.black),
                  ),
                ),
                Text('${tweetUser.sinceId}'),
                ClipOval(
                  child: SizedBox(
                    height: 40,
                    child: tweetUser.invalidUrl
                        ? const Icon(
                            Icons.error,
                            color: Colors.red,
                          )
                        : CachedNetworkImage(
                            imageUrl: tweetUser.profileImageUrl,
                            height: 50,
                            fit: BoxFit.scaleDown,
                            placeholder: (context, url) => const CircularProgressIndicator(),
                            errorWidget: (context, url, error) {
                              debugPrint('tweetUserContainer-invalidProfilePic(${tweetUser.username}, $url,$error)');
                              tweetUser.invalidUrl = true;
                              return const Icon(Icons.error, color: Colors.red);
                            },
                          ),
                  ),
                ),
                if (onDelete != null) IconButton(onPressed: onDelete, icon: const Icon(Icons.delete)),
                // if (onEdit != null) IconButton(onPressed: onEdit, icon: const Icon(Icons.edit)),
              ],
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tweetHead = ref.watch(providerTweetHeader);
    debugPrint('twitterUserWidget(${tweetHead.tweetUsers.length})');
    return AnimatedList(
      initialItemCount: tweetHead.tweetUsers.length,
      itemBuilder: (BuildContext context, int index, animation) {
        return SizeTransition(sizeFactor: animation, child: _createListItem(context, ref, tweetHead, index));
      },
      key: tweetHead.tweetUserKey,
    );
  }

  Widget _createListItem(BuildContext context, WidgetRef ref, TweetListHeader tweetHead, int index) => tweetUserContainer(context, tweetHead.tweetUsers[index],
      onRefresh: () {
        logUi('tweet user refresh pressed: ${tweetHead.tweetUsers[index].id}');
        tweetHead.refreshTweetsFromUser(tweetHead.tweetUsers[index]);
      }, onDelete: () {
        logUi('tweet user delete pressed: ${tweetHead.tweetUsers[index].id}');
        _deleteTweetUser(context, ref, index, tweetHead);
      });
}
