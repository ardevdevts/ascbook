import 'package:ascbook/features/annotations/book_note.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses a Readest highlight with its note and style', () {
    final note = BookNote.fromJson({
      'id': 'n1',
      'type': 'annotation',
      'cfi': 'epubcfi(/6/4!/4/2/6,/1:0,/1:13)',
      'xpointer0': '/body/DocFragment[5]/body/p/text().1',
      'xpointer1': '/body/DocFragment[5]/body/p/text().18',
      'text': 'The Pool of Tears',
      'style': 'highlight',
      'color': 'yellow',
      'note': 'Tears',
      'createdAt': 1000,
      'updatedAt': 2000,
      'futureField': 'keep me',
    });

    expect(note.noteType, BookNoteType.annotation);
    expect(note.isHighlight, isTrue);
    expect(note.isAnnotationEntry, isTrue);
    expect(note.highlightStyle, HighlightStyle.highlight);
    expect(note.cfi, 'epubcfi(/6/4!/4/2/6,/1:0,/1:13)');
    expect(note.xpointer0, '/body/DocFragment[5]/body/p/text().1');
    expect(note.text, 'The Pool of Tears');
    expect(note.color, 'yellow');
    expect(note.note, 'Tears');
    expect(note.raw['futureField'], 'keep me');
  });

  test(
    'Readest export shape drops AscBook position but keeps unknown fields',
    () {
      final note = BookNote(
        id: 'n2',
        type: BookNoteType.excerpt.value,
        cfi: 'epubcfi(/6/2)',
        note: '',
        positionJson: {'v': 1, 'spine': 0, 'node': 1, 'offset': 2},
        createdAt: 10,
        updatedAt: 20,
        raw: const {'customHint': 7},
      );
      final json = note.toReadestJson();
      expect(json.containsKey('positionJson'), isFalse);
      expect(json['type'], 'excerpt');
      expect(json['createdAt'], 10);
      expect(json['updatedAt'], 20);
      expect(json['customHint'], 7);
      expect(note.toJson()['positionJson'], isNotNull);
    },
  );

  test('handles legacy timestamps and unknown note types', () {
    final note = BookNote.fromJson({
      'id': 'old',
      'type': 'bookmark',
      'cfi': 'epubcfi(/6/2)',
      'note': 'Here',
      'created': 500,
      'modified': 900,
    });
    expect(note.createdAt, 500);
    expect(note.updatedAt, 900);
    expect(note.isBookmark, isTrue);
    expect(note.toJson().containsKey('created'), isFalse);

    final future = BookNote.fromJson({'id': 'x', 'type': 'future-kind'});
    expect(future.type, 'future-kind');
    expect(future.noteType, isNull);
    expect(BookNoteTypeX.from('ink'), BookNoteType.ink);
    expect(HighlightStyleX.from('squiggly'), HighlightStyle.squiggly);
  });
}
