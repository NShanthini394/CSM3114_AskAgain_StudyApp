import 'package:material_ui/material_ui.dart';

import '../data/notebook.dart';
import 'common.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Formats an ISO-8601 date string (e.g. `2026-05-14`) as `14 May 2026`.
String examDate(String value) {
  final date = DateTime.parse(value);
  return '${date.day} ${_monthNames[date.month - 1]} ${date.year}';
}

/// Form page for creating a new exam goal or editing an existing [exam].
class ExamEditorPage extends StatefulWidget {
  const ExamEditorPage({super.key, this.exam});

  final StudyRecord? exam;

  @override
  State<ExamEditorPage> createState() => _ExamEditorPageState();
}

class _ExamEditorPageState extends State<ExamEditorPage> {
  // --- Fields & Controllers ---

  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.exam?['name'] ?? '',
  );

  late String? _selectedSubject = widget.exam?['subject'];
  late DateTime? _selectedDate = widget.exam == null
      ? null
      : DateTime.parse(widget.exam!['date']);
  bool _isSaving = false;
  String _errorMessage = '';

  // --- Lifecycle ---

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  // --- Actions ---

  Future<void> _pickExamDate() async {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final initialDate =
        _selectedDate != null && _selectedDate!.isAfter(todayStart)
        ? _selectedDate!
        : todayStart;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: todayStart,
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _saveExam() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedDate == null) {
      setState(() => _errorMessage = 'Choose an exam date.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = '';
    });

    try {
      await context.book.save({
        'id': widget.exam?['id'] ?? newId(),
        'kind': 'exam',
        'name': _nameController.text.trim(),
        'subject': _selectedSubject,
        'date': today(_selectedDate),
      });
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) setState(() => _errorMessage = error.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  // --- UI Builders ---

  Widget _buildSubjectDropdown(Notebook book) {
    final initialSubject = book.records.containsKey(_selectedSubject)
        ? _selectedSubject
        : null;

    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: initialSubject,
      decoration: const InputDecoration(labelText: 'Subject'),
      items: [
        for (final subject in book.rows('subject'))
          DropdownMenuItem(
            value: subject['id'] as String,
            child: Text(
              subject['name'],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (value) => _selectedSubject = value,
      validator: (value) => value == null ? 'Choose a subject' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = context.book;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.exam == null ? 'Add Exam' : 'Edit Exam'),
      ),
      body: Form(
        key: _formKey,
        child: PageBody([
          TextFormField(
            controller: _nameController,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Exam Name',
              hintText: 'e.g. Midterm',
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter the exam name' : null,
          ),
          _buildSubjectDropdown(book),
          OutlinedButton.icon(
            icon: const Icon(Icons.calendar_month),
            label: Text(
              _selectedDate == null
                  ? 'Choose exam date'
                  : examDate(today(_selectedDate)),
            ),
            onPressed: _pickExamDate,
          ),
          if (_errorMessage.isNotEmpty)
            Text(
              _errorMessage,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton(
            onPressed: _isSaving ? null : _saveExam,
            child: Text(_isSaving ? 'Saving…' : 'Save exam'),
          ),
        ]),
      ),
    );
  }
}
