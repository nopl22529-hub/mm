/// One channel the signed-in account is subscribed to on YouTube,
/// parsed from Innertube responses (`browse` FEchannels or `guide`).
class YoutubeSubscription {
  const YoutubeSubscription({
    required this.channelId,
    required this.title,
    this.avatarUrl,
  });

  final String channelId;
  final String title;
  final String? avatarUrl;

  /// Parses a `browse` FEchannels response: channel renderers with
  /// a channelId, title, and thumbnail, wherever they sit in the
  /// section tree.
  static List<YoutubeSubscription> fromChannelsFeedResponse(
    Map<String, dynamic> json,
  ) {
    final found = <String, YoutubeSubscription>{};

    void visit(Object? node) {
      if (node is Map<String, dynamic>) {
        for (final key in const ['channelRenderer', 'gridChannelRenderer']) {
          final renderer = node[key];
          if (renderer is Map<String, dynamic>) {
            final channelId = renderer['channelId'];
            if (channelId is String && channelId.startsWith('UC')) {
              found[channelId] = YoutubeSubscription(
                channelId: channelId,
                title: _textOf(renderer['title']) ?? channelId,
                avatarUrl: _thumbnailOf(renderer['thumbnail']),
              );
            }
          }
        }

        // Newer FEchannels layout: channels as lockups.
        final lockup = node['lockupViewModel'];
        if (lockup is Map<String, dynamic>) {
          final contentId = lockup['contentId'];
          final contentType = lockup['contentType'];
          if (contentId is String &&
              contentId.startsWith('UC') &&
              (contentType == null ||
                  contentType.toString().contains('CHANNEL'))) {
            String? title;
            final metadata = lockup['metadata'];
            if (metadata is Map<String, dynamic>) {
              final meta = metadata['lockupMetadataViewModel'];
              if (meta is Map<String, dynamic>) {
                title = _textOf(meta['title']);
              }
            }
            found[contentId] = YoutubeSubscription(
              channelId: contentId,
              title: title ?? contentId,
              avatarUrl: _lockupAvatar(lockup),
            );
          }
        }

        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(json);
    return found.values.toList();
  }

  /// Extracts the unique channels from a `browse` FEsubscriptions
  /// feed response (videos from subscribed channels). Used when
  /// the direct channel-list endpoints are unavailable; coverage
  /// is limited to channels with videos in the fetched pages.
  static List<YoutubeSubscription> fromSubscriptionsFeedResponse(
    Map<String, dynamic> json,
  ) {
    final found = <String, YoutubeSubscription>{};

    void add(String? channelId, String? title, String? avatarUrl) {
      if (channelId != null && channelId.startsWith('UC')) {
        found.putIfAbsent(
          channelId,
          () => YoutubeSubscription(
            channelId: channelId,
            title: title ?? channelId,
            avatarUrl: avatarUrl,
          ),
        );
      }
    }

    void visit(Object? node) {
      if (node is Map<String, dynamic>) {
        final video = node['videoRenderer'] ?? node['compactVideoRenderer'];
        if (video is Map<String, dynamic>) {
          String? avatarUrl;
          final supported = video['channelThumbnailSupportedRenderers'];
          if (supported is Map<String, dynamic>) {
            final withLink = supported['channelThumbnailWithLinkRenderer'];
            if (withLink is Map<String, dynamic>) {
              avatarUrl = _thumbnailOf(withLink['thumbnail']);
            }
          }
          add(
            _browseIdOf(video['ownerText']) ??
                _browseIdOf(video['longBylineText']) ??
                _browseIdOf(video['shortBylineText']),
            _textOf(video['ownerText']) ??
                _textOf(video['longBylineText']) ??
                _textOf(video['shortBylineText']),
            avatarUrl,
          );
        }

        final lockup = node['lockupViewModel'];
        if (lockup is Map<String, dynamic>) {
          final contentType = lockup['contentType'];
          if (contentType == null || contentType.toString().contains('VIDEO')) {
            final metadata = lockup['metadata'];
            if (metadata is Map<String, dynamic>) {
              final meta = metadata['lockupMetadataViewModel'];
              if (meta is Map<String, dynamic>) {
                String? avatarUrl;
                final image = meta['image'];
                if (image is Map<String, dynamic>) {
                  final avatar = image['avatarViewModel'];
                  if (avatar is Map<String, dynamic>) {
                    avatarUrl = _thumbnailOf(avatar['image']) ??
                        _sourcesOf(avatar['image']);
                  }
                }
                final rows = meta['metadata'];
                if (rows is Map<String, dynamic>) {
                  final contentMetadata = rows['contentMetadataViewModel'];
                  if (contentMetadata is Map<String, dynamic>) {
                    final metadataRows = contentMetadata['metadataRows'];
                    if (metadataRows is List && metadataRows.isNotEmpty) {
                      final first = metadataRows.first;
                      if (first is Map<String, dynamic>) {
                        final parts = first['metadataParts'];
                        if (parts is List && parts.isNotEmpty) {
                          final part = parts.first;
                          if (part is Map<String, dynamic>) {
                            add(
                              _browseIdOf(part['text']),
                              _textOf(part['text']),
                              avatarUrl,
                            );
                          }
                        }
                      }
                    }
                  }
                }
              }
            }
          }
        }

        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(json);
    return found.values.toList();
  }

  /// Finds a continuation token for paging a browse response.
  static String? continuationTokenOf(Map<String, dynamic> json) {
    String? token;

    void visit(Object? node) {
      if (token != null) return;
      if (node is Map<String, dynamic>) {
        final item = node['continuationItemRenderer'];
        if (item is Map<String, dynamic>) {
          final endpoint = item['continuationEndpoint'];
          if (endpoint is Map<String, dynamic>) {
            final command = endpoint['continuationCommand'];
            if (command is Map<String, dynamic> && command['token'] is String) {
              token = command['token'] as String;
              return;
            }
          }
        }
        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(json);
    return token;
  }

  static String? _browseIdOf(Object? node) {
    if (node is Map<String, dynamic>) {
      final runs = node['runs'];
      if (runs is List) {
        for (final run in runs) {
          if (run is Map<String, dynamic>) {
            final endpoint = run['navigationEndpoint'];
            if (endpoint is Map<String, dynamic>) {
              final browse = endpoint['browseEndpoint'];
              if (browse is Map<String, dynamic>) {
                final browseId = browse['browseId'];
                if (browseId is String && browseId.startsWith('UC')) {
                  return browseId;
                }
              }
            }
          }
        }
      }
      final commandRuns = node['commandRuns'];
      if (commandRuns is List) {
        for (final run in commandRuns) {
          if (run is Map<String, dynamic>) {
            final onTap = run['onTap'];
            if (onTap is Map<String, dynamic>) {
              final command = onTap['innertubeCommand'];
              if (command is Map<String, dynamic>) {
                final browse = command['browseEndpoint'];
                if (browse is Map<String, dynamic>) {
                  final browseId = browse['browseId'];
                  if (browseId is String && browseId.startsWith('UC')) {
                    return browseId;
                  }
                }
              }
            }
          }
        }
      }
      final endpoint = node['navigationEndpoint'];
      if (endpoint is Map<String, dynamic>) {
        final browse = endpoint['browseEndpoint'];
        if (browse is Map<String, dynamic>) {
          final browseId = browse['browseId'];
          if (browseId is String && browseId.startsWith('UC')) {
            return browseId;
          }
        }
      }
    }
    return null;
  }

  /// Parses a `guide` response: guide entries whose browse endpoint
  /// points at a channel.
  static List<YoutubeSubscription> fromGuideResponse(
    Map<String, dynamic> json,
  ) {
    final found = <String, YoutubeSubscription>{};

    void visit(Object? node) {
      if (node is Map<String, dynamic>) {
        final entry = node['guideEntryRenderer'];
        if (entry is Map<String, dynamic>) {
          final endpoint = entry['navigationEndpoint'];
          if (endpoint is Map<String, dynamic>) {
            final browse = endpoint['browseEndpoint'];
            if (browse is Map<String, dynamic>) {
              final browseId = browse['browseId'];
              if (browseId is String && browseId.startsWith('UC')) {
                found[browseId] = YoutubeSubscription(
                  channelId: browseId,
                  title: _textOf(entry['formattedTitle']) ?? browseId,
                  avatarUrl: _thumbnailOf(entry['thumbnail']),
                );
              }
            }
          }
        }
        for (final child in node.values) {
          visit(child);
        }
      } else if (node is List) {
        for (final child in node) {
          visit(child);
        }
      }
    }

    visit(json);
    return found.values.toList();
  }

  static String? _textOf(Object? node) {
    if (node is String) return node;
    if (node is Map<String, dynamic>) {
      final content = node['content'];
      if (content is String) return content;
      final simple = node['simpleText'];
      if (simple is String) return simple;
      final runs = node['runs'];
      if (runs is List) {
        final buffer = StringBuffer();
        for (final run in runs) {
          if (run is Map<String, dynamic> && run['text'] is String) {
            buffer.write(run['text']);
          }
        }
        if (buffer.isNotEmpty) return buffer.toString();
      }
    }
    return null;
  }

  static String? _lockupAvatar(Map<String, dynamic> lockup) {
    final image = lockup['contentImage'];
    if (image is Map<String, dynamic>) {
      for (final key in const ['avatarViewModel', 'thumbnailViewModel']) {
        final viewModel = image[key];
        if (viewModel is Map<String, dynamic>) {
          final inner = viewModel['image'];
          final url = _thumbnailOf(inner) ?? _sourcesOf(inner);
          if (url != null) return url;
        }
      }
    }
    return null;
  }

  static String? _sourcesOf(Object? node) {
    if (node is Map<String, dynamic>) {
      final sources = node['sources'];
      if (sources is List && sources.isNotEmpty) {
        final last = sources.last;
        if (last is Map<String, dynamic> && last['url'] is String) {
          var url = last['url'] as String;
          if (url.startsWith('//')) url = 'https:$url';
          return url;
        }
      }
    }
    return null;
  }

  static String? _thumbnailOf(Object? node) {
    if (node is Map<String, dynamic>) {
      final thumbs = node['thumbnails'];
      if (thumbs is List && thumbs.isNotEmpty) {
        final last = thumbs.last;
        if (last is Map<String, dynamic> && last['url'] is String) {
          var url = last['url'] as String;
          if (url.startsWith('//')) url = 'https:$url';
          return url;
        }
      }
    }
    return null;
  }
}
