// ignore_for_file: lines_longer_than_80_chars

import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class QuizQuestion {
  QuizQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctAnswerIndex,
    required this.explanation,
    required this.difficulty,
  });

  factory QuizQuestion.fromJson(
          Map<String, dynamic> json, int id, String difficulty) =>
      QuizQuestion(
        id: id,
        question: json['question'] ?? '',
        options: List<String>.from(json['options'] ?? []),
        correctAnswerIndex: json['correctAnswerIndex'] ?? 0,
        explanation: json['explanation'] ?? '',
        difficulty: difficulty,
      );
  final int id;
  final String question;
  final List<String> options;
  final int correctAnswerIndex;
  final String explanation;
  final String difficulty;
}

class AIQuizService {
  // API Configuration
  // Set this in SharedPreferences, don't hardcode in production
  static const String openAiBaseUrl =
      'https://api.openai.com/v1/chat/completions';

  /// Generate quiz questions from video content using AI
  static Future<List<QuizQuestion>> generateQuizFromVideo({
    required String videoTitle,
    required String videoDescription,
    required String apiKey,
  }) async {
    // If API key is empty or invalid, use offline quiz generator
    if (apiKey.isEmpty || !apiKey.startsWith('sk-')) {
      debugPrint('⚠️ Invalid API key. Using offline quiz generator.');
      return _generateOfflineQuiz(videoTitle, videoDescription);
    }

    try {
      final easyQuestions = await _generateQuestionsWithDifficulty(
        videoTitle,
        videoDescription,
        'Easy',
        5,
        apiKey,
      );

      final hardQuestions = await _generateQuestionsWithDifficulty(
        videoTitle,
        videoDescription,
        'Hard',
        5,
        apiKey,
      );

      if (easyQuestions.isNotEmpty || hardQuestions.isNotEmpty) {
        final allQuestions = [...easyQuestions, ...hardQuestions];
        return allQuestions;
      }

      // Fallback to offline if API fails
      debugPrint('API returned no questions. Using offline generator.');
      return _generateOfflineQuiz(videoTitle, videoDescription);
    } on Exception catch (e) {
      debugPrint(
          'Error generating quiz from API: $e. Using offline generator.');
      return _generateOfflineQuiz(videoTitle, videoDescription);
    }
  }

  static Future<List<QuizQuestion>> _generateQuestionsWithDifficulty(
    String videoTitle,
    String videoDescription,
    String difficulty,
    int numQuestions,
    String apiKey,
  ) async {
    final prompt = _buildQuizPrompt(
      videoTitle,
      videoDescription,
      difficulty,
      numQuestions,
    );

    try {
      final response = await http
          .post(
            Uri.parse(openAiBaseUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': 'gpt-3.5-turbo',
              'messages': [
                {
                  'role': 'system',
                  'content': 'You are an expert educator. Generate '
                      'high-quality multiple-choice questions to test '
                      'student understanding.',
                },
                {
                  'role': 'user',
                  'content': prompt,
                }
              ],
              'temperature': 0.7,
              'max_tokens': 3000,
            }),
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        final content = jsonResponse['choices'][0]['message']['content'];

        return _parseQuizResponse(content, difficulty);
      } else {
        debugPrint('API Error: ${response.statusCode} - ${response.body}');
        return [];
      }
    } on Exception catch (e) {
      debugPrint('Error calling OpenAI API: $e');
      throw Exception('Failed to generate quiz: $e');
    }
  }

  static String _buildQuizPrompt(
    String videoTitle,
    String videoDescription,
    String difficulty,
    int numQuestions,
  ) =>
      '''
Generate exactly $numQuestions $difficulty multiple-choice questions about this video:

Video Title: $videoTitle
Video Description: $videoDescription

Requirements:
1. Generate EXACTLY $numQuestions questions
2. Each question has 4 options (indices 0, 1, 2, 3)
3. One correct answer marked by correctAnswerIndex
4. Brief explanation for the correct answer
5. For $difficulty difficulty: ${difficulty == 'Easy' ? 'test basic understanding' : 'test deeper understanding and application'}
6. Mark questions progressively harder within the category

IMPORTANT: Respond ONLY with a valid JSON array, no markdown, no extra text.

Format:
[
  {
    "question": "What is...",
    "options": ["Option A", "Option B", "Option C", "Option D"],
    "correctAnswerIndex": 0,
    "explanation": "This is correct because..."
  }
]''';

  static List<QuizQuestion> _parseQuizResponse(
    String content,
    String difficulty,
  ) {
    try {
      // Remove markdown code blocks if present
      final cleanContent = content
          .replaceFirst(RegExp(r'^```json\s*'), '')
          .replaceFirst(RegExp(r'^```\s*'), '')
          .replaceAll(RegExp(r'```\s*$'), '');

      final jsonArray = jsonDecode(cleanContent) as List;

      return jsonArray.asMap().entries.map((entry) {
        final index = entry.key;
        final json = entry.value as Map<String, dynamic>;
        return QuizQuestion.fromJson(json, index, difficulty);
      }).toList();
    } on Exception catch (e) {
      debugPrint('Error parsing quiz response: $e');
      return [];
    }
  }

  /// Generate 10 offline quiz questions based on video content
  /// No API key required
  /// ✅ Dynamically generates questions from video title + description
  /// No API needed — works fully offline
  static List<QuizQuestion> _generateOfflineQuiz(
    String videoTitle,
    String videoDescription,
  ) {
    final topic = videoTitle.isNotEmpty ? videoTitle : 'this topic';
    final desc = videoDescription.isNotEmpty
        ? videoDescription
        : 'concepts related to $topic';

    return [
    
      QuizQuestion(
        id: 1,
        question: 'What is the main subject covered in "$topic"?',
        options: [
          'The core concepts of $topic',
          'An unrelated subject',
          'Only advanced theory',
          'Historical background only',
        ],
        correctAnswerIndex: 0,
        explanation:
            'The video focuses on teaching the core concepts of $topic.',
        difficulty: 'Easy',
      ),
      QuizQuestion(
        id: 2,
        question: 'What is the best way to learn $topic effectively?',
        options: [
          'Practice regularly and apply concepts',
          'Read once and never revisit',
          'Skip examples and focus on theory',
          'Memorize without understanding',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Regular practice and applying concepts is the most effective learning strategy.',
        difficulty: 'Easy',
      ),
      QuizQuestion(
        id: 3,
        question: 'Which of these describes $topic best?',
        options: [
          if (desc.length > 60) desc.substring(0, 60) else desc,
          'A completely unrelated concept',
          'A deprecated technology',
          'Only used in research',
        ],
        correctAnswerIndex: 0,
        explanation: 'This matches the description provided for the video.',
        difficulty: 'Easy',
      ),
      QuizQuestion(
        id: 4,
        question: 'Why is understanding $topic important?',
        options: [
          'It builds foundational knowledge for further learning',
          'It has no practical use',
          'It is only for experts',
          'It is outdated',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Understanding $topic provides a strong foundation for advanced concepts.',
        difficulty: 'Easy',
      ),
      QuizQuestion(
        id: 5,
        question: 'What should a beginner focus on when starting with $topic?',
        options: [
          'Core fundamentals and basic examples',
          'The most complex aspects first',
          'Skipping basics entirely',
          'Only watching videos without practicing',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Beginners should always start with fundamentals before moving to advanced topics.',
        difficulty: 'Easy',
      ),

      // ── Hard Questions ──────────────────────────────────
      QuizQuestion(
        id: 6,
        question: 'How would you apply the concepts of $topic in a real project?',
        options: [
          'By identifying relevant use cases and implementing step by step',
          'By ignoring the theory completely',
          'By copying code without understanding',
          'By applying unrelated concepts',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Real-world application requires identifying use cases and systematic implementation.',
        difficulty: 'Hard',
      ),
      QuizQuestion(
        id: 7,
        question: 'What is a common challenge when working with $topic?',
        options: [
          'Understanding edge cases and debugging issues',
          'There are no challenges',
          'It is too simple to have challenges',
          'Only experts face challenges',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Edge cases and debugging are common challenges in any technical topic.',
        difficulty: 'Hard',
      ),
      QuizQuestion(
        id: 8,
        question: 'Which approach leads to mastery of $topic?',
        options: [
          'Consistent practice, building projects, and reviewing mistakes',
          'Watching videos once without practice',
          'Only reading documentation',
          'Avoiding difficult problems',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Mastery comes from consistent practice and learning from mistakes.',
        difficulty: 'Hard',
      ),
      QuizQuestion(
        id: 9,
        question: 'How does $topic connect to other related concepts?',
        options: [
          'It builds on fundamentals and connects to advanced topics',
          'It is completely isolated',
          'It has no connection to other topics',
          'It only applies to one specific field',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Most topics are interconnected and build upon each other progressively.',
        difficulty: 'Hard',
      ),
      QuizQuestion(
        id: 10,
        question: 'What distinguishes an expert in $topic from a beginner?',
        options: [
          'Deep understanding, problem-solving ability, and practical experience',
          'Just knowing the theory',
          'Having more study materials',
          'Spending more time watching videos',
        ],
        correctAnswerIndex: 0,
        explanation:
            'Experts combine deep knowledge with practical experience and strong problem-solving skills.',
        difficulty: 'Hard',
      ),
    ];
  }


  /// Generate explanation for why answer is wrong
  static Future<String> generateExplanation({
    required String question,
    required String selectedAnswer,
    required String correctAnswer,
    required String explanation,
    required String apiKey,
  }) async {
    final prompt = '''
A student answered a quiz question incorrectly. Help them understand why:

Question: $question
Student's Answer: $selectedAnswer
Correct Answer: $correctAnswer
Why it's correct: $explanation

Provide a brief, encouraging explanation (2-3 sentences) that:
1. Acknowledges their answer
2. Explains why the correct answer is better
3. Reinforces the key learning point''';

    try {
      final response = await http
          .post(
            Uri.parse(openAiBaseUrl),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $apiKey',
            },
            body: jsonEncode({
              'model': 'gpt-3.5-turbo',
              'messages': [
                {
                  'role': 'system',
                  'content':
                      'You are a helpful tutor explaining why answers are '
                          'incorrect in a supportive way.',
                },
                {
                  'role': 'user',
                  'content': prompt,
                }
              ],
              'temperature': 0.7,
              'max_tokens': 200,
            }),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final jsonResponse = jsonDecode(response.body);
        return jsonResponse['choices'][0]['message']['content'] ?? '';
      } else {
        return '''
$explanation

Note: Your answer "$selectedAnswer" was incorrect. 
The right answer is "$correctAnswer".''';
      }
    } on Exception {
      return '$explanation\n\nNote: Your answer "$selectedAnswer" was '
          'incorrect. The right answer is "$correctAnswer".';
    }
  }
}
