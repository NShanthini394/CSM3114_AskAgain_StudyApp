/// Data models for AI-generated and manual visual study notes.
library;

typedef VisualSummaryStyle = String;

/// Supported layout styles for visual study notes.
const visualSummaryStyles = <VisualSummaryStyle>[
  'Process',
  'Compare',
  'Concept map',
];

// --- Node Model ---

/// A single study point / flashcard node inside a [VisualSummary].
class VisualSummaryNode {
  const VisualSummaryNode({
    required this.label,
    required this.detail,
    this.frontQuestion = '',
    this.id = '',
    this.sourcePage,
    this.evidence = '',
    this.group = '',
    this.imagePath,
    this.imageData,
  });

  final String id;
  final String label;
  final String detail;
  final String frontQuestion;
  final int? sourcePage;
  final String evidence;
  final String group;
  final String? imagePath;
  final String? imageData;

  /// Serialises this node for Firestore or local JSON storage.
  Map<String, dynamic> toMap() => {
    if (id.isNotEmpty) 'id': id,
    'label': label,
    'detail': detail,
    if (frontQuestion.isNotEmpty) 'frontQuestion': frontQuestion,
    if (sourcePage != null) 'sourcePage': sourcePage,
    'evidence': evidence,
    'group': group,
    if (imagePath != null) 'imagePath': imagePath,
    if (imageData != null) 'imageData': imageData,
  };

  factory VisualSummaryNode.fromMap(Map value) => VisualSummaryNode(
    id: value['id']?.toString() ?? '',
    label: value['label']?.toString() ?? '',
    detail: value['detail']?.toString() ?? '',
    frontQuestion: value['frontQuestion']?.toString() ?? '',
    sourcePage: value['sourcePage'] is num
        ? (value['sourcePage'] as num).toInt()
        : null,
    evidence: value['evidence']?.toString() ?? '',
    group: value['group']?.toString() ?? '',
    imagePath: value['imagePath']?.toString(),
    imageData: value['imageData']?.toString(),
  );
}

// --- Link Model ---

/// A directed relationship between two nodes in a concept map.
class VisualSummaryLink {
  const VisualSummaryLink({
    required this.from,
    required this.to,
    required this.relation,
  });

  final String from;
  final String to;
  final String relation;

  Map<String, dynamic> toMap() => {
    'from': from,
    'to': to,
    'relation': relation,
  };

  factory VisualSummaryLink.fromMap(Map value) => VisualSummaryLink(
    from: value['from']?.toString() ?? '',
    to: value['to']?.toString() ?? '',
    relation: value['relation']?.toString() ?? '',
  );
}

// --- Summary Model ---

/// Complete visual study notes document containing structured nodes and links.
class VisualSummary {
  const VisualSummary({
    required this.title,
    required this.takeaway,
    required this.style,
    required this.nodes,
    this.links = const [],
  });

  final String title;
  final String takeaway;
  final VisualSummaryStyle style;
  final List<VisualSummaryNode> nodes;
  final List<VisualSummaryLink> links;

  Map<String, dynamic> toMap() => {
    'title': title,
    'takeaway': takeaway,
    'style': style,
    'nodes': nodes.map((node) => node.toMap()).toList(),
    'links': links.map((link) => link.toMap()).toList(),
  };

  factory VisualSummary.fromMap(Map value) => VisualSummary(
    title: value['title']?.toString() ?? 'Visual summary',
    takeaway: value['takeaway']?.toString() ?? '',
    style: visualSummaryStyles.contains(value['style'])
        ? value['style'] as String
        : 'Concept map',
    nodes: (value['nodes'] as List? ?? const [])
        .whereType<Map>()
        .map(VisualSummaryNode.fromMap)
        .toList(),
    links: (value['links'] as List? ?? const [])
        .whereType<Map>()
        .map(VisualSummaryLink.fromMap)
        .toList(),
  );
}
