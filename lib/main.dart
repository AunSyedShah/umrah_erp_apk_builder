import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'todo_api.dart';

void main() => runApp(const TodoApp());

const _ink = Color(0xFF211D33);
const _muted = Color(0xFF6C667D);
const _accent = Color(0xFF6347C7);
const _border = Color(0xFFE8E3F1);
const _canvas = Color(0xFFF8F6FC);

class TodoApp extends StatelessWidget {
  const TodoApp({super.key, this.client});

  final http.Client? client;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Daylist',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _accent),
        scaffoldBackgroundColor: _canvas,
        textTheme: ThemeData.light().textTheme.apply(
          bodyColor: _ink,
          displayColor: _ink,
        ),
      ),
      home: TodoPage(client: client),
    );
  }
}

enum _Filter {
  all('All'),
  active('Active'),
  done('Completed');

  const _Filter(this.label);
  final String label;
}

enum _TaskAction { edit, delete }

enum _Priority {
  low('Low', Color(0xFF227447)),
  medium('Medium', Color(0xFF885704)),
  high('High', Color(0xFFB12D40));

  const _Priority(this.label, this.color);

  final String label;
  final Color color;

  static _Priority? fromApi(String? value) {
    final normalized = value?.trim().toLowerCase();
    return values.where((priority) => priority.name == normalized).firstOrNull;
  }
}

class _PriorityLabel extends StatelessWidget {
  const _PriorityLabel(this.label, this.color);

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

class TodoPage extends StatefulWidget {
  const TodoPage({super.key, this.client});

  final http.Client? client;

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  late final _client = widget.client ?? http.Client();
  late final _api = TodoApi(_client);
  List<Todo>? _tasks;
  var _busy = false;
  var _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    if (widget.client == null) _client.close();
    super.dispose();
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runRequest(
    Future<void> Function() request, {
    required String failureMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await request();
    } catch (_) {
      if (mounted) _showError(failureMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() => _runRequest(() async {
    final tasks = await _api.list();
    if (mounted) setState(() => _tasks = tasks);
  }, failureMessage: 'Could not load tasks. Try refreshing.');

  void _applySavedTask(Todo saved) {
    final index = _tasks!.indexWhere((task) => task.id == saved.id);
    if (index == -1) {
      _tasks!.insert(0, saved);
      if (_filter == _Filter.done) _filter = _Filter.active;
    } else {
      _tasks![index] = saved;
    }
  }

  Future<void> _edit([Todo? task]) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => _TaskEditor(
      task: task,
      onSave: (description, priority, deadline) async {
        final saved = await _api.save(
          id: task?.id,
          description: description,
          priority: priority,
          deadline: deadline,
          isCompleted: task?.isCompleted ?? false,
        );
        if (mounted) setState(() => _applySavedTask(saved));
      },
    ),
  );

  Future<void> _toggle(Todo task, bool completed) => _runRequest(() async {
    final saved = await _api.save(
      id: task.id,
      description: task.description,
      priority: task.priority,
      deadline: task.deadline,
      isCompleted: completed,
    );
    if (mounted) setState(() => _applySavedTask(saved));
  }, failureMessage: 'Could not update this task. Try again.');

  Future<void> _delete(Todo task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text(task.description),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _runRequest(() async {
      await _api.delete(task.id);
      if (mounted) {
        setState(() => _tasks!.removeWhere((item) => item.id == task.id));
      }
    }, failureMessage: 'Could not delete this task. Try again.');
  }

  @override
  Widget build(BuildContext context) {
    final tasks = _tasks;
    final visibleTasks = tasks?.where(
      (task) => switch (_filter) {
        _Filter.all => true,
        _Filter.active => !task.isCompleted,
        _Filter.done => task.isCompleted,
      },
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Header(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 36, 20, 32),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'My tasks',
                            style: TextStyle(
                              fontSize: 42,
                              height: 1.08,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -2,
                            ),
                          ),
                          const SizedBox(height: 25),
                          if (tasks != null) ...[
                            _ProgressCard(
                              completed: tasks
                                  .where((task) => task.isCompleted)
                                  .length,
                              total: tasks.length,
                            ),
                            const SizedBox(height: 22),
                          ],
                          Material(
                            color: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                              side: const BorderSide(color: _border),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (tasks != null) ...[
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Align(
                                            alignment: Alignment.centerLeft,
                                            child: FilledButton.icon(
                                              onPressed: _busy
                                                  ? null
                                                  : () => _edit(),
                                              icon: const Icon(
                                                Icons.add_rounded,
                                              ),
                                              label: const Text('Add task'),
                                              style: FilledButton.styleFrom(
                                                backgroundColor: _accent,
                                                minimumSize: const Size(0, 48),
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(12),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Refresh tasks',
                                          onPressed: _busy ? null : _refresh,
                                          icon: const Icon(
                                            Icons.refresh_rounded,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        for (final filter in _Filter.values)
                                          FilterChip(
                                            label: Text(filter.label),
                                            showCheckmark: false,
                                            selected: _filter == filter,
                                            selectedColor: const Color(
                                              0xFFEDE6FF,
                                            ),
                                            backgroundColor: Colors.white,
                                            labelStyle: TextStyle(
                                              color: _filter == filter
                                                  ? _accent
                                                  : _muted,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            side: BorderSide(
                                              color: _filter == filter
                                                  ? const Color(0xFFEDE6FF)
                                                  : _border,
                                            ),
                                            shape: const StadiumBorder(),
                                            onSelected: (_) => setState(
                                              () => _filter = filter,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                  ],
                                  if (_busy)
                                    const LinearProgressIndicator(
                                      semanticsLabel: 'Updating tasks',
                                    ),
                                  if (tasks == null && !_busy)
                                    Center(
                                      child: TextButton.icon(
                                        onPressed: _refresh,
                                        icon: const Icon(Icons.refresh_rounded),
                                        label: const Text(
                                          'Retry loading tasks',
                                        ),
                                      ),
                                    ),
                                  if (visibleTasks != null &&
                                      visibleTasks.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 30,
                                      ),
                                      child: Text(
                                        switch (_filter) {
                                          _Filter.all =>
                                            'Add a task to get started.',
                                          _Filter.active =>
                                            'You’re all caught up.',
                                          _Filter.done =>
                                            'No completed tasks yet.',
                                        },
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(color: _muted),
                                      ),
                                    ),
                                  if (visibleTasks != null)
                                    for (final task in visibleTasks) ...[
                                      const Divider(height: 1, color: _border),
                                      _taskRow(task),
                                    ],
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _taskRow(Todo task) {
    final localizations = MaterialLocalizations.of(context);
    final priority = _Priority.fromApi(task.priority);
    final date = localizations.formatShortDate(task.deadline);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(task.deadline),
    );
    return Row(
      key: ValueKey(task.id),
      children: [
        Expanded(
          child: CheckboxListTile(
            value: task.isCompleted,
            onChanged: _busy ? null : (value) => _toggle(task, value!),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            activeColor: _accent,
            checkboxShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(5),
            ),
            side: const BorderSide(color: Color(0xFFABA1BB), width: 1.5),
            title: Text(
              task.description,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                decoration: task.isCompleted
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(
                spacing: 8,
                runSpacing: 3,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _PriorityLabel(
                    priority?.label ?? task.priority,
                    priority?.color ?? _muted,
                  ),
                  Text('$date, $time'),
                ],
              ),
            ),
          ),
        ),
        PopupMenuButton<_TaskAction>(
          tooltip: 'Task actions for ${task.description}',
          enabled: !_busy,
          onSelected: (action) => switch (action) {
            _TaskAction.edit => _edit(task),
            _TaskAction.delete => _delete(task),
          },
          itemBuilder: (context) => const [
            PopupMenuItem(value: _TaskAction.edit, child: Text('Edit')),
            PopupMenuItem(value: _TaskAction.delete, child: Text('Delete')),
          ],
        ),
      ],
    );
  }
}

class _TaskEditor extends StatefulWidget {
  const _TaskEditor({required this.task, required this.onSave});

  final Todo? task;
  final Future<void> Function(
    String description,
    String priority,
    DateTime deadline,
  )
  onSave;

  @override
  State<_TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends State<_TaskEditor> {
  final _form = GlobalKey<FormState>();
  late final _description = TextEditingController(
    text: widget.task?.description,
  );
  late var _priority = _Priority.fromApi(widget.task?.priority);
  late var _deadline =
      widget.task?.deadline ?? DateTime.now().add(const Duration(days: 1));
  var _saving = false;
  var _failed = false;

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  void _setDeadline(DateTime date, TimeOfDay time) {
    setState(() {
      _deadline = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      );
    });
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _deadline,
      firstDate: DateTime(_deadline.year < 1970 ? _deadline.year : 1970),
      lastDate: DateTime(
        _deadline.year > today.year + 25 ? _deadline.year + 1 : today.year + 25,
      ),
    );
    if (mounted && date != null) {
      _setDeadline(date, TimeOfDay.fromDateTime(_deadline));
    }
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_deadline),
    );
    if (mounted && time != null) _setDeadline(_deadline, time);
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      await widget.onSave(
        _description.text.trim(),
        _priority?.label ?? widget.task!.priority,
        _deadline,
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
      return;
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    final date = localizations.formatMediumDate(_deadline);
    final time = localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(_deadline),
    );
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.task == null ? 'Add task' : 'Edit task'),
        content: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _description,
                enabled: !_saving,
                autofocus: true,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Description'),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Enter a description' : null,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<_Priority>(
                initialValue: _priority,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Priority'),
                hint: Text(widget.task?.priority ?? 'Choose a priority'),
                items: [
                  for (final priority in _Priority.values)
                    DropdownMenuItem(
                      value: priority,
                      child: _PriorityLabel(priority.label, priority.color),
                    ),
                ],
                onChanged: _saving ? null : (value) => _priority = value,
                validator: (value) => value == null && widget.task == null
                    ? 'Choose a priority'
                    : null,
              ),
              const SizedBox(height: 18),
              const Text('Deadline'),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: _saving ? null : _pickDate,
                    child: Text(date),
                  ),
                  OutlinedButton(
                    onPressed: _saving ? null : _pickTime,
                    child: Text(time),
                  ),
                ],
              ),
              if (_failed)
                Text(
                  'Could not save this task. Try again.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save task'),
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: _border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: _accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Flexible(
                child: Text(
                  'Daylist',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.completed, required this.total});

  final int completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final progress = total == 0 ? 0.0 : completed / total;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 21),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          colors: [Color(0xFF241942), Color(0xFF45307B)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Progress',
                  style: TextStyle(
                    color: Color(0xFFD9CCFC),
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '$completed of $total tasks done',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.6,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox.square(
            dimension: 65,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  backgroundColor: const Color(0xFF6B568D),
                  color: const Color(0xFFD1BCFF),
                  semanticsLabel: 'Task completion',
                ),
                Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ExcludeSemantics(
                      child: Text(
                        '${(progress * 100).round()}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
