import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:news_common/tweet_encode.dart';
import 'package:rss_feed_reader/providers/tweet_list.dart';
import 'package:rss_feed_reader/utils/color_constants.dart';
import 'package:rss_feed_reader/utils/misc_functions.dart';
import 'package:rss_feed_reader/utils/ui_log.dart';

class TwitterWidget extends ConsumerWidget {
  const TwitterWidget({super.key});
  static const double twitterListWidth = 400;

  static Widget tweetContainer(BuildContext context, TweetEncodeBase tweet, {bool isRetweet = false, void Function()? onDelete, void Function()? onUpdateProfilePic}) => Stack(
        children: [
          Positioned(
            child: Container(
              margin: const EdgeInsets.only(bottom: 5, left: 25),
              decoration: BoxDecoration(
                border: Border.all(width: 2),
                borderRadius: BorderRadius.circular(5),
                color: tweet.isRetweet ? ColorContants.bodyTweetRetweet : ColorContants.bodyTweet,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    constraints: const BoxConstraints.tightFor(width: twitterListWidth - 80),
                    color: tweet.isRetweet ? ColorContants.titleTweetRetweet : ColorContants.titleTweet,
                    child: Row(
                      children: [
                        Flexible(child: Center(child: Text('${tweet.parentUser.name}(${tweet.parentUser.username})', style: Theme.of(context).textTheme.titleSmall))),
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Text(
                            smartDateTime(tweet.createdAt),
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (tweet.isRetweet) tweetContainer(context, tweet.retweet!, isRetweet: true, onDelete: onDelete),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        constraints: const BoxConstraints.tightFor(width: twitterListWidth - 80),
                        margin: const EdgeInsets.only(left: 2),
                        child: Linkify(
                          text: tweet.text,
                          onOpen: (link) => launchURL(link.text),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      if (!isRetweet)
                        ClipOval(
                          child: Container(
                            height: 35,
                            width: 35,
                            decoration: BoxDecoration(
                              color: Colors.green[900],
                            ),
                            child: IconButton(
                              onPressed: onDelete,
                              icon: const Icon(Icons.playlist_add_check),
                              color: Colors.green[100],
                              splashRadius: 20,
                              iconSize: 20,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (tweet.parentUser.profileImageUrl.isNotEmpty)
            Positioned(
              child: ClipOval(
                child: GestureDetector(
                  onTap: () {
                    logUi('tweet profile tapped: ${tweet.id}');
                    launchURL(tweet.tweetWebUrl);
                  },
                  child: CachedNetworkImage(
                    imageUrl: tweet.parentUser.profileImageUrl,
                    height: 35,
                    fit: BoxFit.scaleDown,
                    placeholder: (context, url) => const CircularProgressIndicator(),
                    errorWidget: (context, url, error) {
                      debugPrint('tweetUserContainer-invalidProfilePic(${tweet.parentUser.username}, $url,$error)');
                      if (!tweet.parentUser.invalidUrl) {
                        tweet.parentUser.invalidUrl = true;
                        onUpdateProfilePic?.call();
                      }
                      return const Icon(Icons.error, color: Colors.red);
                    },
                  ),
                ),
              ),
            ),
        ],
      );
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final twitterHead = ref.watch(providerTweetHeader);
    // debugPrint('${twitterHead.tweets.length}, twitterHead.fetchUserInfo(twitterHead.tweets[index].tweetUserId)');
    return AnimatedList(
      reverse: true,
      initialItemCount: twitterHead.tweets.length,
      itemBuilder: (BuildContext context, int index, animation) {
        return SizeTransition(
            sizeFactor: animation,
            child: tweetContainer(context, twitterHead.tweets[index],
                onDelete: () {
                  logUi('tweet seen pressed: ${twitterHead.tweets[index].id}');
                  ref.read(providerTweetHeader).removeTweet(twitterHead.tweets[index].id);
                },
                onUpdateProfilePic: () => ref.read(providerTweetHeader).checkAndUpdateUserInfo(twitterHead.tweets[index].parentUser)));
      },
      key: twitterHead.tweetKey,
    );
  }
}
