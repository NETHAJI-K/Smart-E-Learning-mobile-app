import 'dart:async';

import 'package:flutter/material.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

const bool kIsWeb = identical(0, 0.0);

class VideoPlayerWidget extends StatefulWidget {
  const VideoPlayerWidget({
    required this.videoUrl,
    this.onProgressUpdate,
    super.key,
  });

  final String videoUrl;
  final Function(double)? onProgressUpdate;

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  late YoutubePlayerController _mobileController;
  bool _hasError = false;
  String? _videoId;
  bool _isInitialized = false;
  Timer? _progressTimer;
  double _lastReportedProgress = 0;
  int _videoDurationSeconds = 0;
  int _currentPositionSeconds = 0;
  DateTime? _playStartTime;
  @override
  void initState() {
    super.initState();
    _initPlayer();
  }

  void _initPlayer() {
    try {
      // Extract video ID from various YouTube URL formats
      final videoId = _extractVideoId(widget.videoUrl);

      debugPrint('📹 Input URL: ${widget.videoUrl}');
      debugPrint('🔍 Extracted Video ID: $videoId');

      if (videoId == null || videoId.isEmpty) {
        debugPrint('❌ Could not extract video ID from: ${widget.videoUrl}');
        if (mounted) {
          setState(() => _hasError = true);
        }
        return;
      }

      _videoId = videoId;
      debugPrint('✅ Using Video ID: $videoId');

      // Initialize based on platform
      if (kIsWeb) {
        // Web not supported in this widget, use YouTube web directly
        debugPrint('⚠️ Web platform not supported in this widget');
        if (mounted) {
          setState(() => _hasError = true);
        }
      } else {
        _initMobilePlayer(videoId);
      }

      if (mounted) {
        setState(() => _isInitialized = true);
      }
    } on Exception catch (e) {
      debugPrint('❌ Init error: $e');
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  void _initMobilePlayer(String videoId) {
    try {
      _mobileController = YoutubePlayerController(
        initialVideoId: videoId,
        flags: const YoutubePlayerFlags(
          autoPlay: false,
          mute: false,
          showLiveFullscreenButton: true,
          hideControls: false,
        ),
      );
      debugPrint('✅ Mobile player initialized');

      // Add listener for progress tracking
      _mobileController.addListener(_updateMobileProgress);

      // Start periodic progress check
      _startProgressTracking();
    } on Exception catch (e) {
      debugPrint('❌ Mobile player error: $e');
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  void _updateMobileProgress() {
    try {
      if (!mounted) return;

      final playerValue = _mobileController.value;
      final currentPosition = playerValue.position;
      final isPlaying = playerValue.isPlaying;

      // Track actual playback time
      if (isPlaying) {
        _playStartTime ??= DateTime.now();
      } else {
        if (_playStartTime != null) {
          _playStartTime = null;
        }
      }

      _currentPositionSeconds = currentPosition.inSeconds;

      // Get video metadata to calculate actual duration
      if (_videoDurationSeconds == 0) {
        _videoDurationSeconds = _mobileController.metadata.duration.inSeconds;
        if (_videoDurationSeconds > 0) {
          debugPrint(
            '📹 Got duration from metadata: ${_videoDurationSeconds}s',
          );
        }
      }

      // Calculate progress based on actual video position
      if (_videoDurationSeconds > 0) {
        final progressPercentage =
            (_currentPositionSeconds / _videoDurationSeconds) * 100;

        if ((progressPercentage - _lastReportedProgress).abs() >= 0.5) {
          _lastReportedProgress = progressPercentage;
          widget.onProgressUpdate?.call(progressPercentage.clamp(0, 100));
          debugPrint(
            '⏱️ Mobile: ${_currentPositionSeconds}s / ${_videoDurationSeconds}s '
            '= ${progressPercentage.toStringAsFixed(1)}% | '
            'Playing: $isPlaying',
          );
        }
      } else if (_currentPositionSeconds > 0) {
        // Try to fetch duration
        _fetchVideoDuration();
      }
    } on Exception catch (e) {
      debugPrint('⚠️ Progress update error: $e');
    }
  }

  Future<void> _fetchVideoDuration() async {
    try {
      if (_videoId == null || _videoDurationSeconds > 0) return;

      final metadata = _mobileController.metadata;

      // Try to get duration from metadata
      if (metadata.duration.inSeconds > 0) {
        _videoDurationSeconds = metadata.duration.inSeconds;
        debugPrint(
          '✅ Duration from metadata: ${_videoDurationSeconds}s '
          '(${_videoDurationSeconds ~/ 60}m ${_videoDurationSeconds % 60}s)',
        );
        return;
      }

      // If not available from metadata, use backend API to fetch duration
      // For now, estimate as 60 minutes
      _videoDurationSeconds = 3600;
      debugPrint(
        'ℹ️ Using default duration: ${_videoDurationSeconds}s (60 minutes)',
      );
    } catch (e) {
      debugPrint('⚠️ Could not fetch duration: $e');
      _videoDurationSeconds = 3600; // Fallback to 60 minutes
    }
  }

  void _startProgressTracking() {
    _progressTimer?.cancel();
    // Check every 500ms for more responsive updates
    _progressTimer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => _updateMobileProgress(),
    );
  }

  /// Extract video ID from various YouTube URL formats
  String? _extractVideoId(String urlParam) {
    if (urlParam.isEmpty) {
      return null;
    }

    try {
      final urlTrimmed = urlParam.trim();

      // Method 1: Use YoutubePlayer's built-in method
      final extractedId = YoutubePlayer.convertUrlToId(urlTrimmed);
      if (extractedId != null && extractedId.isNotEmpty) {
        return extractedId;
      }

      // Method 2: Format - https://www.youtube.com/watch?v=VIDEO_ID
      final regExp = RegExp(
        r'(https?:\/\/)?(www\.)?(youtube|youtu|youtube-nocookie)\.(com|be)\/'
        r'(?:watch\?v=|embed\/|v\/)?([a-zA-Z0-9_-]{11})',
      );
      final match = regExp.firstMatch(urlTrimmed);
      if (match != null && match.group(5) != null) {
        return match.group(5);
      }

      // Method 3: Query parameter
      if (urlTrimmed.contains('?')) {
        final uri = Uri.parse(urlTrimmed);
        final vParam = uri.queryParameters['v'];
        if (vParam != null && vParam.isNotEmpty) {
          return vParam;
        }
      }

      // Method 4: Direct 11-char video ID
      if (urlTrimmed.length == 11 &&
          RegExp(r'^[a-zA-Z0-9_-]*$').hasMatch(urlTrimmed)) {
        return urlTrimmed;
      }

      // Method 5: youtu.be/VIDEO_ID
      if (urlTrimmed.contains('youtu.be/')) {
        return urlTrimmed.split('youtu.be/').last.split('?').first;
      }
    } on Exception catch (e) {
      debugPrint('❌ Error extracting video ID: $e');
    }

    return null;
  }

  @override
  void dispose() {
    try {
      _progressTimer?.cancel();
      _mobileController.removeListener(_updateMobileProgress);
      _mobileController.dispose();
    } on Exception catch (e) {
      debugPrint('⚠️ Dispose error: $e');
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return _buildErrorWidget(
        'Invalid video URL',
        'Please check the link',
        false,
      );
    }

    if (!_isInitialized || _videoId == null) {
      return _buildLoadingWidget();
    }

    // Platform-specific rendering
    return Container(
      color: Colors.black,
      child: YoutubePlayer(
        controller: _mobileController,
        showVideoProgressIndicator: true,
        progressIndicatorColor: Colors.red,
        progressColors: const ProgressBarColors(
          playedColor: Colors.red,
          handleColor: Colors.redAccent,
        ),
      ),
    );
  }

  Widget _buildLoadingWidget() => Container(
        height: 220,
        color: Colors.black,
        child: const Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                'Loading video...',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      );

  Widget _buildErrorWidget(String title, String subtitle, bool showBtn) =>
      Container(
        height: 220,
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.play_circle_outline,
                color: Colors.white54,
                size: 48,
              ),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      );
}
