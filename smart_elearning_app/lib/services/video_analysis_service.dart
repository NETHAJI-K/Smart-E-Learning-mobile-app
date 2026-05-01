import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class VideoAnalysisService {
  // ✅ Uses same Groq API as chatbot
  static const String _groqUrl =
      'https://api.groq.com/openai/v1/chat/completions';
  static String _apiKey = '';

  /// Set Groq API key (same key as StudentVideoChatabotService)
  static set apiKey(String key) {
    _apiKey = key;
  }

  /// Generate comprehensive video analysis with summary, key points, and objectives
  static Future<Map<String, dynamic>> analyzeVideo({
    required String videoTitle,
    required String videoDescription,
    required String courseTitle,
  }) async {
    if (_apiKey.isEmpty) {
      debugPrint('❌ Video Analysis: API key is empty');
      return {
        'summary': 'API key not configured. Please set the Groq API key.',
        'keyPoints': [],
        'learningObjectives': [],
      };
    }
    
    // On web, use simpler analysis due to CORS restrictions
    if (kIsWeb) {
      return _generateWebFallbackAnalysis(videoTitle, videoDescription);
    }

    try {
      final analysisPrompt = '''
Analyze this video and provide structured analysis:

Video Title: "$videoTitle"
Course: "$courseTitle"
Description: "$videoDescription"

Provide JSON response with exactly this structure (no markdown, pure JSON):
{
  "summary": "2-3 sentence summary of what this video teaches",
  "keyPoints": [
    "Important concept 1",
    "Important concept 2",
    "Important concept 3"
  ],
  "learningObjectives": [
    "Student will understand X",
    "Student will learn Y",
    "Student will be able to Z"
  ]
}

IMPORTANT: Return ONLY valid JSON, no other text.
''';

      final response = await http.post(
        Uri.parse(_groqUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_apiKey',
        },
        body: jsonEncode({
          'model': 'llama-3.3-70b-versatile',
          'messages': [
            {
              'role': 'system',
              'content':
                  'You are a helpful AI assistant that analyzes educational videos. Always respond with ONLY valid JSON, no other text.',
            },
            {
              'role': 'user',
              'content': analysisPrompt,
            },
          ],
          'max_tokens': 1000,
          'temperature': 0.7,
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final analysisText =
            data['choices'][0]['message']['content'] as String;

        // Extract JSON from response
        final jsonMatch = RegExp(r'\{.*\}', dotAll: true).firstMatch(analysisText);
        if (jsonMatch != null) {
          final analysis = jsonDecode(jsonMatch.group(0)!);
          return {
            'summary': analysis['summary'] ?? 'Unable to generate summary',
            'keyPoints': List<String>.from(analysis['keyPoints'] ?? []),
            'learningObjectives':
                List<String>.from(analysis['learningObjectives'] ?? []),
          };
        } else {
          return {
            'summary': analysisText,
            'keyPoints': [],
            'learningObjectives': [],
          };
        }
      } else {
        debugPrint('❌ Video Analysis API Error: ${response.statusCode}');
        debugPrint('Response: ${response.body}');
        return {
          'summary':
              'Could not analyze video. API Error: ${response.statusCode}. Please try again.',
          'keyPoints': [],
          'learningObjectives': [],
        };
      }
    } on TimeoutException catch (e) {
      debugPrint('⏱️ Video Analysis Timeout: $e');
      return {
        'summary': 'Video analysis timed out. Please check your connection.',
        'keyPoints': [],
        'learningObjectives': [],
      };
    } on Exception catch (e) {
      debugPrint('❌ Video Analysis Exception: $e');
      return {
        'summary': 'Error analyzing video: $e',
        'keyPoints': [],
        'learningObjectives': [],
      };
    }
  }

  /// Web fallback analysis (to avoid CORS issues)
  static Future<Map<String, dynamic>> _generateWebFallbackAnalysis(
    String videoTitle,
    String videoDescription,
  ) async {
    try {
      debugPrint('ℹ️ Using web fallback analysis for: $videoTitle');
      return {
        'summary':
            'This video covers $videoTitle. $videoDescription. Watch carefully and take notes on the key concepts presented.',
        'keyPoints': [
          'Understanding $videoTitle',
          'Application in learning',
          'Take detailed notes',
        ],
        'learningObjectives': [
          'Learn about $videoTitle',
          'Understand the core concepts',
          'Apply the knowledge to assignments',
        ],
      };
    } on Exception catch (e) {
      debugPrint('❌ Web fallback analysis error: $e');
      return {
        'summary': 'Video loaded. Review the content carefully.',
        'keyPoints': [],
        'learningObjectives': [],
      };
    }
  }

  /// Format analysis for chatbot context
  static String formatAnalysisForContext(Map<String, dynamic> analysis) {
    final buffer = StringBuffer();
    buffer.writeln('VIDEO CONTEXT:');
    buffer.writeln('Summary: ${analysis['summary']}');

    final keyPoints = analysis['keyPoints'] as List;
    if (keyPoints.isNotEmpty) {
      buffer.writeln('Key Points: ${keyPoints.join(", ")}');
    }

    return buffer.toString();
  }
}
