// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $DecksTable extends Decks with TableInfo<$DecksTable, DeckRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DecksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    description,
    sortOrder,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'decks';
  @override
  VerificationContext validateIntegrity(
    Insertable<DeckRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DeckRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DeckRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $DecksTable createAlias(String alias) {
    return $DecksTable(attachedDatabase, alias);
  }
}

class DeckRow extends DataClass implements Insertable<DeckRow> {
  final String id;
  final String name;
  final String description;
  final int sortOrder;
  final int createdAtMs;
  final int updatedAtMs;
  const DeckRow({
    required this.id,
    required this.name,
    required this.description,
    required this.sortOrder,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['description'] = Variable<String>(description);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  DecksCompanion toCompanion(bool nullToAbsent) {
    return DecksCompanion(
      id: Value(id),
      name: Value(name),
      description: Value(description),
      sortOrder: Value(sortOrder),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory DeckRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DeckRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String>(json['description']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String>(description),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  DeckRow copyWith({
    String? id,
    String? name,
    String? description,
    int? sortOrder,
    int? createdAtMs,
    int? updatedAtMs,
  }) => DeckRow(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  DeckRow copyWithCompanion(DecksCompanion data) {
    return DeckRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DeckRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, name, description, sortOrder, createdAtMs, updatedAtMs);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DeckRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.description == this.description &&
          other.sortOrder == this.sortOrder &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class DecksCompanion extends UpdateCompanion<DeckRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> description;
  final Value<int> sortOrder;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const DecksCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DecksCompanion.insert({
    required String id,
    required String name,
    this.description = const Value.absent(),
    this.sortOrder = const Value.absent(),
    required int createdAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<DeckRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? description,
    Expression<int>? sortOrder,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DecksCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? description,
    Value<int>? sortOrder,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return DecksCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DecksCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CardsTable extends Cards with TableInfo<$CardsTable, CardRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CardsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<String> deckId = GeneratedColumn<String>(
    'deck_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _frontMeta = const VerificationMeta('front');
  @override
  late final GeneratedColumn<String> front = GeneratedColumn<String>(
    'front',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _backMeta = const VerificationMeta('back');
  @override
  late final GeneratedColumn<String> back = GeneratedColumn<String>(
    'back',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tagsJsonMeta = const VerificationMeta(
    'tagsJson',
  );
  @override
  late final GeneratedColumn<String> tagsJson = GeneratedColumn<String>(
    'tags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _frontNormMeta = const VerificationMeta(
    'frontNorm',
  );
  @override
  late final GeneratedColumn<String> frontNorm = GeneratedColumn<String>(
    'front_norm',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMsMeta = const VerificationMeta(
    'createdAtMs',
  );
  @override
  late final GeneratedColumn<int> createdAtMs = GeneratedColumn<int>(
    'created_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    deckId,
    front,
    back,
    tagsJson,
    frontNorm,
    sortOrder,
    createdAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cards';
  @override
  VerificationContext validateIntegrity(
    Insertable<CardRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    } else if (isInserting) {
      context.missing(_deckIdMeta);
    }
    if (data.containsKey('front')) {
      context.handle(
        _frontMeta,
        front.isAcceptableOrUnknown(data['front']!, _frontMeta),
      );
    } else if (isInserting) {
      context.missing(_frontMeta);
    }
    if (data.containsKey('back')) {
      context.handle(
        _backMeta,
        back.isAcceptableOrUnknown(data['back']!, _backMeta),
      );
    } else if (isInserting) {
      context.missing(_backMeta);
    }
    if (data.containsKey('tags_json')) {
      context.handle(
        _tagsJsonMeta,
        tagsJson.isAcceptableOrUnknown(data['tags_json']!, _tagsJsonMeta),
      );
    }
    if (data.containsKey('front_norm')) {
      context.handle(
        _frontNormMeta,
        frontNorm.isAcceptableOrUnknown(data['front_norm']!, _frontNormMeta),
      );
    } else if (isInserting) {
      context.missing(_frontNormMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('created_at_ms')) {
      context.handle(
        _createdAtMsMeta,
        createdAtMs.isAcceptableOrUnknown(
          data['created_at_ms']!,
          _createdAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_createdAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CardRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CardRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deck_id'],
      )!,
      front: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}front'],
      )!,
      back: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}back'],
      )!,
      tagsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tags_json'],
      )!,
      frontNorm: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}front_norm'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      createdAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $CardsTable createAlias(String alias) {
    return $CardsTable(attachedDatabase, alias);
  }
}

class CardRow extends DataClass implements Insertable<CardRow> {
  final String id;
  final String deckId;
  final String front;
  final String back;
  final String tagsJson;
  final String frontNorm;
  final int sortOrder;
  final int createdAtMs;
  final int updatedAtMs;
  const CardRow({
    required this.id,
    required this.deckId,
    required this.front,
    required this.back,
    required this.tagsJson,
    required this.frontNorm,
    required this.sortOrder,
    required this.createdAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['deck_id'] = Variable<String>(deckId);
    map['front'] = Variable<String>(front);
    map['back'] = Variable<String>(back);
    map['tags_json'] = Variable<String>(tagsJson);
    map['front_norm'] = Variable<String>(frontNorm);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at_ms'] = Variable<int>(createdAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  CardsCompanion toCompanion(bool nullToAbsent) {
    return CardsCompanion(
      id: Value(id),
      deckId: Value(deckId),
      front: Value(front),
      back: Value(back),
      tagsJson: Value(tagsJson),
      frontNorm: Value(frontNorm),
      sortOrder: Value(sortOrder),
      createdAtMs: Value(createdAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory CardRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CardRow(
      id: serializer.fromJson<String>(json['id']),
      deckId: serializer.fromJson<String>(json['deckId']),
      front: serializer.fromJson<String>(json['front']),
      back: serializer.fromJson<String>(json['back']),
      tagsJson: serializer.fromJson<String>(json['tagsJson']),
      frontNorm: serializer.fromJson<String>(json['frontNorm']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAtMs: serializer.fromJson<int>(json['createdAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'deckId': serializer.toJson<String>(deckId),
      'front': serializer.toJson<String>(front),
      'back': serializer.toJson<String>(back),
      'tagsJson': serializer.toJson<String>(tagsJson),
      'frontNorm': serializer.toJson<String>(frontNorm),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAtMs': serializer.toJson<int>(createdAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  CardRow copyWith({
    String? id,
    String? deckId,
    String? front,
    String? back,
    String? tagsJson,
    String? frontNorm,
    int? sortOrder,
    int? createdAtMs,
    int? updatedAtMs,
  }) => CardRow(
    id: id ?? this.id,
    deckId: deckId ?? this.deckId,
    front: front ?? this.front,
    back: back ?? this.back,
    tagsJson: tagsJson ?? this.tagsJson,
    frontNorm: frontNorm ?? this.frontNorm,
    sortOrder: sortOrder ?? this.sortOrder,
    createdAtMs: createdAtMs ?? this.createdAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  CardRow copyWithCompanion(CardsCompanion data) {
    return CardRow(
      id: data.id.present ? data.id.value : this.id,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      front: data.front.present ? data.front.value : this.front,
      back: data.back.present ? data.back.value : this.back,
      tagsJson: data.tagsJson.present ? data.tagsJson.value : this.tagsJson,
      frontNorm: data.frontNorm.present ? data.frontNorm.value : this.frontNorm,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAtMs: data.createdAtMs.present
          ? data.createdAtMs.value
          : this.createdAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CardRow(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('frontNorm: $frontNorm, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    deckId,
    front,
    back,
    tagsJson,
    frontNorm,
    sortOrder,
    createdAtMs,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CardRow &&
          other.id == this.id &&
          other.deckId == this.deckId &&
          other.front == this.front &&
          other.back == this.back &&
          other.tagsJson == this.tagsJson &&
          other.frontNorm == this.frontNorm &&
          other.sortOrder == this.sortOrder &&
          other.createdAtMs == this.createdAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class CardsCompanion extends UpdateCompanion<CardRow> {
  final Value<String> id;
  final Value<String> deckId;
  final Value<String> front;
  final Value<String> back;
  final Value<String> tagsJson;
  final Value<String> frontNorm;
  final Value<int> sortOrder;
  final Value<int> createdAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const CardsCompanion({
    this.id = const Value.absent(),
    this.deckId = const Value.absent(),
    this.front = const Value.absent(),
    this.back = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.frontNorm = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CardsCompanion.insert({
    required String id,
    required String deckId,
    required String front,
    required String back,
    this.tagsJson = const Value.absent(),
    required String frontNorm,
    required int sortOrder,
    required int createdAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       deckId = Value(deckId),
       front = Value(front),
       back = Value(back),
       frontNorm = Value(frontNorm),
       sortOrder = Value(sortOrder),
       createdAtMs = Value(createdAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<CardRow> custom({
    Expression<String>? id,
    Expression<String>? deckId,
    Expression<String>? front,
    Expression<String>? back,
    Expression<String>? tagsJson,
    Expression<String>? frontNorm,
    Expression<int>? sortOrder,
    Expression<int>? createdAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (deckId != null) 'deck_id': deckId,
      if (front != null) 'front': front,
      if (back != null) 'back': back,
      if (tagsJson != null) 'tags_json': tagsJson,
      if (frontNorm != null) 'front_norm': frontNorm,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAtMs != null) 'created_at_ms': createdAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CardsCompanion copyWith({
    Value<String>? id,
    Value<String>? deckId,
    Value<String>? front,
    Value<String>? back,
    Value<String>? tagsJson,
    Value<String>? frontNorm,
    Value<int>? sortOrder,
    Value<int>? createdAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return CardsCompanion(
      id: id ?? this.id,
      deckId: deckId ?? this.deckId,
      front: front ?? this.front,
      back: back ?? this.back,
      tagsJson: tagsJson ?? this.tagsJson,
      frontNorm: frontNorm ?? this.frontNorm,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<String>(deckId.value);
    }
    if (front.present) {
      map['front'] = Variable<String>(front.value);
    }
    if (back.present) {
      map['back'] = Variable<String>(back.value);
    }
    if (tagsJson.present) {
      map['tags_json'] = Variable<String>(tagsJson.value);
    }
    if (frontNorm.present) {
      map['front_norm'] = Variable<String>(frontNorm.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAtMs.present) {
      map['created_at_ms'] = Variable<int>(createdAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CardsCompanion(')
          ..write('id: $id, ')
          ..write('deckId: $deckId, ')
          ..write('front: $front, ')
          ..write('back: $back, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('frontNorm: $frontNorm, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAtMs: $createdAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CardReviewStatesTable extends CardReviewStates
    with TableInfo<$CardReviewStatesTable, CardReviewStateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CardReviewStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cardIdMeta = const VerificationMeta('cardId');
  @override
  late final GeneratedColumn<String> cardId = GeneratedColumn<String>(
    'card_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES cards (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _streakMeta = const VerificationMeta('streak');
  @override
  late final GeneratedColumn<int> streak = GeneratedColumn<int>(
    'streak',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _intervalDaysMeta = const VerificationMeta(
    'intervalDays',
  );
  @override
  late final GeneratedColumn<int> intervalDays = GeneratedColumn<int>(
    'interval_days',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _dueAtMsMeta = const VerificationMeta(
    'dueAtMs',
  );
  @override
  late final GeneratedColumn<int> dueAtMs = GeneratedColumn<int>(
    'due_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _learningRemainingMeta = const VerificationMeta(
    'learningRemaining',
  );
  @override
  late final GeneratedColumn<int> learningRemaining = GeneratedColumn<int>(
    'learning_remaining',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _learningDayKeyMeta = const VerificationMeta(
    'learningDayKey',
  );
  @override
  late final GeneratedColumn<int> learningDayKey = GeneratedColumn<int>(
    'learning_day_key',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReviewedAtMsMeta = const VerificationMeta(
    'lastReviewedAtMs',
  );
  @override
  late final GeneratedColumn<int> lastReviewedAtMs = GeneratedColumn<int>(
    'last_reviewed_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _totalReviewsMeta = const VerificationMeta(
    'totalReviews',
  );
  @override
  late final GeneratedColumn<int> totalReviews = GeneratedColumn<int>(
    'total_reviews',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lapseCountMeta = const VerificationMeta(
    'lapseCount',
  );
  @override
  late final GeneratedColumn<int> lapseCount = GeneratedColumn<int>(
    'lapse_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    cardId,
    streak,
    intervalDays,
    dueAtMs,
    learningRemaining,
    learningDayKey,
    lastReviewedAtMs,
    totalReviews,
    lapseCount,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'card_review_states';
  @override
  VerificationContext validateIntegrity(
    Insertable<CardReviewStateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('card_id')) {
      context.handle(
        _cardIdMeta,
        cardId.isAcceptableOrUnknown(data['card_id']!, _cardIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cardIdMeta);
    }
    if (data.containsKey('streak')) {
      context.handle(
        _streakMeta,
        streak.isAcceptableOrUnknown(data['streak']!, _streakMeta),
      );
    }
    if (data.containsKey('interval_days')) {
      context.handle(
        _intervalDaysMeta,
        intervalDays.isAcceptableOrUnknown(
          data['interval_days']!,
          _intervalDaysMeta,
        ),
      );
    }
    if (data.containsKey('due_at_ms')) {
      context.handle(
        _dueAtMsMeta,
        dueAtMs.isAcceptableOrUnknown(data['due_at_ms']!, _dueAtMsMeta),
      );
    } else if (isInserting) {
      context.missing(_dueAtMsMeta);
    }
    if (data.containsKey('learning_remaining')) {
      context.handle(
        _learningRemainingMeta,
        learningRemaining.isAcceptableOrUnknown(
          data['learning_remaining']!,
          _learningRemainingMeta,
        ),
      );
    }
    if (data.containsKey('learning_day_key')) {
      context.handle(
        _learningDayKeyMeta,
        learningDayKey.isAcceptableOrUnknown(
          data['learning_day_key']!,
          _learningDayKeyMeta,
        ),
      );
    }
    if (data.containsKey('last_reviewed_at_ms')) {
      context.handle(
        _lastReviewedAtMsMeta,
        lastReviewedAtMs.isAcceptableOrUnknown(
          data['last_reviewed_at_ms']!,
          _lastReviewedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastReviewedAtMsMeta);
    }
    if (data.containsKey('total_reviews')) {
      context.handle(
        _totalReviewsMeta,
        totalReviews.isAcceptableOrUnknown(
          data['total_reviews']!,
          _totalReviewsMeta,
        ),
      );
    }
    if (data.containsKey('lapse_count')) {
      context.handle(
        _lapseCountMeta,
        lapseCount.isAcceptableOrUnknown(data['lapse_count']!, _lapseCountMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cardId};
  @override
  CardReviewStateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CardReviewStateRow(
      cardId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}card_id'],
      )!,
      streak: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}streak'],
      )!,
      intervalDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_days'],
      )!,
      dueAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_at_ms'],
      )!,
      learningRemaining: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}learning_remaining'],
      )!,
      learningDayKey: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}learning_day_key'],
      ),
      lastReviewedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_reviewed_at_ms'],
      )!,
      totalReviews: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}total_reviews'],
      )!,
      lapseCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lapse_count'],
      )!,
    );
  }

  @override
  $CardReviewStatesTable createAlias(String alias) {
    return $CardReviewStatesTable(attachedDatabase, alias);
  }
}

class CardReviewStateRow extends DataClass
    implements Insertable<CardReviewStateRow> {
  final String cardId;
  final int streak;
  final int intervalDays;
  final int dueAtMs;
  final int learningRemaining;
  final int? learningDayKey;
  final int lastReviewedAtMs;
  final int totalReviews;
  final int lapseCount;
  const CardReviewStateRow({
    required this.cardId,
    required this.streak,
    required this.intervalDays,
    required this.dueAtMs,
    required this.learningRemaining,
    this.learningDayKey,
    required this.lastReviewedAtMs,
    required this.totalReviews,
    required this.lapseCount,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['card_id'] = Variable<String>(cardId);
    map['streak'] = Variable<int>(streak);
    map['interval_days'] = Variable<int>(intervalDays);
    map['due_at_ms'] = Variable<int>(dueAtMs);
    map['learning_remaining'] = Variable<int>(learningRemaining);
    if (!nullToAbsent || learningDayKey != null) {
      map['learning_day_key'] = Variable<int>(learningDayKey);
    }
    map['last_reviewed_at_ms'] = Variable<int>(lastReviewedAtMs);
    map['total_reviews'] = Variable<int>(totalReviews);
    map['lapse_count'] = Variable<int>(lapseCount);
    return map;
  }

  CardReviewStatesCompanion toCompanion(bool nullToAbsent) {
    return CardReviewStatesCompanion(
      cardId: Value(cardId),
      streak: Value(streak),
      intervalDays: Value(intervalDays),
      dueAtMs: Value(dueAtMs),
      learningRemaining: Value(learningRemaining),
      learningDayKey: learningDayKey == null && nullToAbsent
          ? const Value.absent()
          : Value(learningDayKey),
      lastReviewedAtMs: Value(lastReviewedAtMs),
      totalReviews: Value(totalReviews),
      lapseCount: Value(lapseCount),
    );
  }

  factory CardReviewStateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CardReviewStateRow(
      cardId: serializer.fromJson<String>(json['cardId']),
      streak: serializer.fromJson<int>(json['streak']),
      intervalDays: serializer.fromJson<int>(json['intervalDays']),
      dueAtMs: serializer.fromJson<int>(json['dueAtMs']),
      learningRemaining: serializer.fromJson<int>(json['learningRemaining']),
      learningDayKey: serializer.fromJson<int?>(json['learningDayKey']),
      lastReviewedAtMs: serializer.fromJson<int>(json['lastReviewedAtMs']),
      totalReviews: serializer.fromJson<int>(json['totalReviews']),
      lapseCount: serializer.fromJson<int>(json['lapseCount']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cardId': serializer.toJson<String>(cardId),
      'streak': serializer.toJson<int>(streak),
      'intervalDays': serializer.toJson<int>(intervalDays),
      'dueAtMs': serializer.toJson<int>(dueAtMs),
      'learningRemaining': serializer.toJson<int>(learningRemaining),
      'learningDayKey': serializer.toJson<int?>(learningDayKey),
      'lastReviewedAtMs': serializer.toJson<int>(lastReviewedAtMs),
      'totalReviews': serializer.toJson<int>(totalReviews),
      'lapseCount': serializer.toJson<int>(lapseCount),
    };
  }

  CardReviewStateRow copyWith({
    String? cardId,
    int? streak,
    int? intervalDays,
    int? dueAtMs,
    int? learningRemaining,
    Value<int?> learningDayKey = const Value.absent(),
    int? lastReviewedAtMs,
    int? totalReviews,
    int? lapseCount,
  }) => CardReviewStateRow(
    cardId: cardId ?? this.cardId,
    streak: streak ?? this.streak,
    intervalDays: intervalDays ?? this.intervalDays,
    dueAtMs: dueAtMs ?? this.dueAtMs,
    learningRemaining: learningRemaining ?? this.learningRemaining,
    learningDayKey: learningDayKey.present
        ? learningDayKey.value
        : this.learningDayKey,
    lastReviewedAtMs: lastReviewedAtMs ?? this.lastReviewedAtMs,
    totalReviews: totalReviews ?? this.totalReviews,
    lapseCount: lapseCount ?? this.lapseCount,
  );
  CardReviewStateRow copyWithCompanion(CardReviewStatesCompanion data) {
    return CardReviewStateRow(
      cardId: data.cardId.present ? data.cardId.value : this.cardId,
      streak: data.streak.present ? data.streak.value : this.streak,
      intervalDays: data.intervalDays.present
          ? data.intervalDays.value
          : this.intervalDays,
      dueAtMs: data.dueAtMs.present ? data.dueAtMs.value : this.dueAtMs,
      learningRemaining: data.learningRemaining.present
          ? data.learningRemaining.value
          : this.learningRemaining,
      learningDayKey: data.learningDayKey.present
          ? data.learningDayKey.value
          : this.learningDayKey,
      lastReviewedAtMs: data.lastReviewedAtMs.present
          ? data.lastReviewedAtMs.value
          : this.lastReviewedAtMs,
      totalReviews: data.totalReviews.present
          ? data.totalReviews.value
          : this.totalReviews,
      lapseCount: data.lapseCount.present
          ? data.lapseCount.value
          : this.lapseCount,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CardReviewStateRow(')
          ..write('cardId: $cardId, ')
          ..write('streak: $streak, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('dueAtMs: $dueAtMs, ')
          ..write('learningRemaining: $learningRemaining, ')
          ..write('learningDayKey: $learningDayKey, ')
          ..write('lastReviewedAtMs: $lastReviewedAtMs, ')
          ..write('totalReviews: $totalReviews, ')
          ..write('lapseCount: $lapseCount')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    cardId,
    streak,
    intervalDays,
    dueAtMs,
    learningRemaining,
    learningDayKey,
    lastReviewedAtMs,
    totalReviews,
    lapseCount,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CardReviewStateRow &&
          other.cardId == this.cardId &&
          other.streak == this.streak &&
          other.intervalDays == this.intervalDays &&
          other.dueAtMs == this.dueAtMs &&
          other.learningRemaining == this.learningRemaining &&
          other.learningDayKey == this.learningDayKey &&
          other.lastReviewedAtMs == this.lastReviewedAtMs &&
          other.totalReviews == this.totalReviews &&
          other.lapseCount == this.lapseCount);
}

class CardReviewStatesCompanion extends UpdateCompanion<CardReviewStateRow> {
  final Value<String> cardId;
  final Value<int> streak;
  final Value<int> intervalDays;
  final Value<int> dueAtMs;
  final Value<int> learningRemaining;
  final Value<int?> learningDayKey;
  final Value<int> lastReviewedAtMs;
  final Value<int> totalReviews;
  final Value<int> lapseCount;
  final Value<int> rowid;
  const CardReviewStatesCompanion({
    this.cardId = const Value.absent(),
    this.streak = const Value.absent(),
    this.intervalDays = const Value.absent(),
    this.dueAtMs = const Value.absent(),
    this.learningRemaining = const Value.absent(),
    this.learningDayKey = const Value.absent(),
    this.lastReviewedAtMs = const Value.absent(),
    this.totalReviews = const Value.absent(),
    this.lapseCount = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CardReviewStatesCompanion.insert({
    required String cardId,
    this.streak = const Value.absent(),
    this.intervalDays = const Value.absent(),
    required int dueAtMs,
    this.learningRemaining = const Value.absent(),
    this.learningDayKey = const Value.absent(),
    required int lastReviewedAtMs,
    this.totalReviews = const Value.absent(),
    this.lapseCount = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : cardId = Value(cardId),
       dueAtMs = Value(dueAtMs),
       lastReviewedAtMs = Value(lastReviewedAtMs);
  static Insertable<CardReviewStateRow> custom({
    Expression<String>? cardId,
    Expression<int>? streak,
    Expression<int>? intervalDays,
    Expression<int>? dueAtMs,
    Expression<int>? learningRemaining,
    Expression<int>? learningDayKey,
    Expression<int>? lastReviewedAtMs,
    Expression<int>? totalReviews,
    Expression<int>? lapseCount,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cardId != null) 'card_id': cardId,
      if (streak != null) 'streak': streak,
      if (intervalDays != null) 'interval_days': intervalDays,
      if (dueAtMs != null) 'due_at_ms': dueAtMs,
      if (learningRemaining != null) 'learning_remaining': learningRemaining,
      if (learningDayKey != null) 'learning_day_key': learningDayKey,
      if (lastReviewedAtMs != null) 'last_reviewed_at_ms': lastReviewedAtMs,
      if (totalReviews != null) 'total_reviews': totalReviews,
      if (lapseCount != null) 'lapse_count': lapseCount,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CardReviewStatesCompanion copyWith({
    Value<String>? cardId,
    Value<int>? streak,
    Value<int>? intervalDays,
    Value<int>? dueAtMs,
    Value<int>? learningRemaining,
    Value<int?>? learningDayKey,
    Value<int>? lastReviewedAtMs,
    Value<int>? totalReviews,
    Value<int>? lapseCount,
    Value<int>? rowid,
  }) {
    return CardReviewStatesCompanion(
      cardId: cardId ?? this.cardId,
      streak: streak ?? this.streak,
      intervalDays: intervalDays ?? this.intervalDays,
      dueAtMs: dueAtMs ?? this.dueAtMs,
      learningRemaining: learningRemaining ?? this.learningRemaining,
      learningDayKey: learningDayKey ?? this.learningDayKey,
      lastReviewedAtMs: lastReviewedAtMs ?? this.lastReviewedAtMs,
      totalReviews: totalReviews ?? this.totalReviews,
      lapseCount: lapseCount ?? this.lapseCount,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cardId.present) {
      map['card_id'] = Variable<String>(cardId.value);
    }
    if (streak.present) {
      map['streak'] = Variable<int>(streak.value);
    }
    if (intervalDays.present) {
      map['interval_days'] = Variable<int>(intervalDays.value);
    }
    if (dueAtMs.present) {
      map['due_at_ms'] = Variable<int>(dueAtMs.value);
    }
    if (learningRemaining.present) {
      map['learning_remaining'] = Variable<int>(learningRemaining.value);
    }
    if (learningDayKey.present) {
      map['learning_day_key'] = Variable<int>(learningDayKey.value);
    }
    if (lastReviewedAtMs.present) {
      map['last_reviewed_at_ms'] = Variable<int>(lastReviewedAtMs.value);
    }
    if (totalReviews.present) {
      map['total_reviews'] = Variable<int>(totalReviews.value);
    }
    if (lapseCount.present) {
      map['lapse_count'] = Variable<int>(lapseCount.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CardReviewStatesCompanion(')
          ..write('cardId: $cardId, ')
          ..write('streak: $streak, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('dueAtMs: $dueAtMs, ')
          ..write('learningRemaining: $learningRemaining, ')
          ..write('learningDayKey: $learningDayKey, ')
          ..write('lastReviewedAtMs: $lastReviewedAtMs, ')
          ..write('totalReviews: $totalReviews, ')
          ..write('lapseCount: $lapseCount, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReviewSessionsTable extends ReviewSessions
    with TableInfo<$ReviewSessionsTable, ReviewSessionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeTypeMeta = const VerificationMeta(
    'scopeType',
  );
  @override
  late final GeneratedColumn<String> scopeType = GeneratedColumn<String>(
    'scope_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deckIdMeta = const VerificationMeta('deckId');
  @override
  late final GeneratedColumn<String> deckId = GeneratedColumn<String>(
    'deck_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES decks (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _queueJsonMeta = const VerificationMeta(
    'queueJson',
  );
  @override
  late final GeneratedColumn<String> queueJson = GeneratedColumn<String>(
    'queue_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _stepSequenceMeta = const VerificationMeta(
    'stepSequence',
  );
  @override
  late final GeneratedColumn<int> stepSequence = GeneratedColumn<int>(
    'step_sequence',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _isRevealedMeta = const VerificationMeta(
    'isRevealed',
  );
  @override
  late final GeneratedColumn<int> isRevealed = GeneratedColumn<int>(
    'is_revealed',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _logicalDayKeyMeta = const VerificationMeta(
    'logicalDayKey',
  );
  @override
  late final GeneratedColumn<int> logicalDayKey = GeneratedColumn<int>(
    'logical_day_key',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _startedAtMsMeta = const VerificationMeta(
    'startedAtMs',
  );
  @override
  late final GeneratedColumn<int> startedAtMs = GeneratedColumn<int>(
    'started_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMsMeta = const VerificationMeta(
    'updatedAtMs',
  );
  @override
  late final GeneratedColumn<int> updatedAtMs = GeneratedColumn<int>(
    'updated_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    scopeType,
    deckId,
    queueJson,
    stepSequence,
    isRevealed,
    status,
    logicalDayKey,
    startedAtMs,
    updatedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewSessionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('scope_type')) {
      context.handle(
        _scopeTypeMeta,
        scopeType.isAcceptableOrUnknown(data['scope_type']!, _scopeTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeTypeMeta);
    }
    if (data.containsKey('deck_id')) {
      context.handle(
        _deckIdMeta,
        deckId.isAcceptableOrUnknown(data['deck_id']!, _deckIdMeta),
      );
    }
    if (data.containsKey('queue_json')) {
      context.handle(
        _queueJsonMeta,
        queueJson.isAcceptableOrUnknown(data['queue_json']!, _queueJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_queueJsonMeta);
    }
    if (data.containsKey('step_sequence')) {
      context.handle(
        _stepSequenceMeta,
        stepSequence.isAcceptableOrUnknown(
          data['step_sequence']!,
          _stepSequenceMeta,
        ),
      );
    }
    if (data.containsKey('is_revealed')) {
      context.handle(
        _isRevealedMeta,
        isRevealed.isAcceptableOrUnknown(data['is_revealed']!, _isRevealedMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('logical_day_key')) {
      context.handle(
        _logicalDayKeyMeta,
        logicalDayKey.isAcceptableOrUnknown(
          data['logical_day_key']!,
          _logicalDayKeyMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_logicalDayKeyMeta);
    }
    if (data.containsKey('started_at_ms')) {
      context.handle(
        _startedAtMsMeta,
        startedAtMs.isAcceptableOrUnknown(
          data['started_at_ms']!,
          _startedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_startedAtMsMeta);
    }
    if (data.containsKey('updated_at_ms')) {
      context.handle(
        _updatedAtMsMeta,
        updatedAtMs.isAcceptableOrUnknown(
          data['updated_at_ms']!,
          _updatedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReviewSessionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewSessionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      scopeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_type'],
      )!,
      deckId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deck_id'],
      ),
      queueJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}queue_json'],
      )!,
      stepSequence: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}step_sequence'],
      )!,
      isRevealed: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_revealed'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      logicalDayKey: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}logical_day_key'],
      )!,
      startedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at_ms'],
      )!,
      updatedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at_ms'],
      )!,
    );
  }

  @override
  $ReviewSessionsTable createAlias(String alias) {
    return $ReviewSessionsTable(attachedDatabase, alias);
  }
}

class ReviewSessionRow extends DataClass
    implements Insertable<ReviewSessionRow> {
  final String id;
  final String scopeType;
  final String? deckId;
  final String queueJson;
  final int stepSequence;
  final int isRevealed;
  final String status;
  final int logicalDayKey;
  final int startedAtMs;
  final int updatedAtMs;
  const ReviewSessionRow({
    required this.id,
    required this.scopeType,
    this.deckId,
    required this.queueJson,
    required this.stepSequence,
    required this.isRevealed,
    required this.status,
    required this.logicalDayKey,
    required this.startedAtMs,
    required this.updatedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['scope_type'] = Variable<String>(scopeType);
    if (!nullToAbsent || deckId != null) {
      map['deck_id'] = Variable<String>(deckId);
    }
    map['queue_json'] = Variable<String>(queueJson);
    map['step_sequence'] = Variable<int>(stepSequence);
    map['is_revealed'] = Variable<int>(isRevealed);
    map['status'] = Variable<String>(status);
    map['logical_day_key'] = Variable<int>(logicalDayKey);
    map['started_at_ms'] = Variable<int>(startedAtMs);
    map['updated_at_ms'] = Variable<int>(updatedAtMs);
    return map;
  }

  ReviewSessionsCompanion toCompanion(bool nullToAbsent) {
    return ReviewSessionsCompanion(
      id: Value(id),
      scopeType: Value(scopeType),
      deckId: deckId == null && nullToAbsent
          ? const Value.absent()
          : Value(deckId),
      queueJson: Value(queueJson),
      stepSequence: Value(stepSequence),
      isRevealed: Value(isRevealed),
      status: Value(status),
      logicalDayKey: Value(logicalDayKey),
      startedAtMs: Value(startedAtMs),
      updatedAtMs: Value(updatedAtMs),
    );
  }

  factory ReviewSessionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewSessionRow(
      id: serializer.fromJson<String>(json['id']),
      scopeType: serializer.fromJson<String>(json['scopeType']),
      deckId: serializer.fromJson<String?>(json['deckId']),
      queueJson: serializer.fromJson<String>(json['queueJson']),
      stepSequence: serializer.fromJson<int>(json['stepSequence']),
      isRevealed: serializer.fromJson<int>(json['isRevealed']),
      status: serializer.fromJson<String>(json['status']),
      logicalDayKey: serializer.fromJson<int>(json['logicalDayKey']),
      startedAtMs: serializer.fromJson<int>(json['startedAtMs']),
      updatedAtMs: serializer.fromJson<int>(json['updatedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'scopeType': serializer.toJson<String>(scopeType),
      'deckId': serializer.toJson<String?>(deckId),
      'queueJson': serializer.toJson<String>(queueJson),
      'stepSequence': serializer.toJson<int>(stepSequence),
      'isRevealed': serializer.toJson<int>(isRevealed),
      'status': serializer.toJson<String>(status),
      'logicalDayKey': serializer.toJson<int>(logicalDayKey),
      'startedAtMs': serializer.toJson<int>(startedAtMs),
      'updatedAtMs': serializer.toJson<int>(updatedAtMs),
    };
  }

  ReviewSessionRow copyWith({
    String? id,
    String? scopeType,
    Value<String?> deckId = const Value.absent(),
    String? queueJson,
    int? stepSequence,
    int? isRevealed,
    String? status,
    int? logicalDayKey,
    int? startedAtMs,
    int? updatedAtMs,
  }) => ReviewSessionRow(
    id: id ?? this.id,
    scopeType: scopeType ?? this.scopeType,
    deckId: deckId.present ? deckId.value : this.deckId,
    queueJson: queueJson ?? this.queueJson,
    stepSequence: stepSequence ?? this.stepSequence,
    isRevealed: isRevealed ?? this.isRevealed,
    status: status ?? this.status,
    logicalDayKey: logicalDayKey ?? this.logicalDayKey,
    startedAtMs: startedAtMs ?? this.startedAtMs,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
  );
  ReviewSessionRow copyWithCompanion(ReviewSessionsCompanion data) {
    return ReviewSessionRow(
      id: data.id.present ? data.id.value : this.id,
      scopeType: data.scopeType.present ? data.scopeType.value : this.scopeType,
      deckId: data.deckId.present ? data.deckId.value : this.deckId,
      queueJson: data.queueJson.present ? data.queueJson.value : this.queueJson,
      stepSequence: data.stepSequence.present
          ? data.stepSequence.value
          : this.stepSequence,
      isRevealed: data.isRevealed.present
          ? data.isRevealed.value
          : this.isRevealed,
      status: data.status.present ? data.status.value : this.status,
      logicalDayKey: data.logicalDayKey.present
          ? data.logicalDayKey.value
          : this.logicalDayKey,
      startedAtMs: data.startedAtMs.present
          ? data.startedAtMs.value
          : this.startedAtMs,
      updatedAtMs: data.updatedAtMs.present
          ? data.updatedAtMs.value
          : this.updatedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewSessionRow(')
          ..write('id: $id, ')
          ..write('scopeType: $scopeType, ')
          ..write('deckId: $deckId, ')
          ..write('queueJson: $queueJson, ')
          ..write('stepSequence: $stepSequence, ')
          ..write('isRevealed: $isRevealed, ')
          ..write('status: $status, ')
          ..write('logicalDayKey: $logicalDayKey, ')
          ..write('startedAtMs: $startedAtMs, ')
          ..write('updatedAtMs: $updatedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    scopeType,
    deckId,
    queueJson,
    stepSequence,
    isRevealed,
    status,
    logicalDayKey,
    startedAtMs,
    updatedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewSessionRow &&
          other.id == this.id &&
          other.scopeType == this.scopeType &&
          other.deckId == this.deckId &&
          other.queueJson == this.queueJson &&
          other.stepSequence == this.stepSequence &&
          other.isRevealed == this.isRevealed &&
          other.status == this.status &&
          other.logicalDayKey == this.logicalDayKey &&
          other.startedAtMs == this.startedAtMs &&
          other.updatedAtMs == this.updatedAtMs);
}

class ReviewSessionsCompanion extends UpdateCompanion<ReviewSessionRow> {
  final Value<String> id;
  final Value<String> scopeType;
  final Value<String?> deckId;
  final Value<String> queueJson;
  final Value<int> stepSequence;
  final Value<int> isRevealed;
  final Value<String> status;
  final Value<int> logicalDayKey;
  final Value<int> startedAtMs;
  final Value<int> updatedAtMs;
  final Value<int> rowid;
  const ReviewSessionsCompanion({
    this.id = const Value.absent(),
    this.scopeType = const Value.absent(),
    this.deckId = const Value.absent(),
    this.queueJson = const Value.absent(),
    this.stepSequence = const Value.absent(),
    this.isRevealed = const Value.absent(),
    this.status = const Value.absent(),
    this.logicalDayKey = const Value.absent(),
    this.startedAtMs = const Value.absent(),
    this.updatedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReviewSessionsCompanion.insert({
    required String id,
    required String scopeType,
    this.deckId = const Value.absent(),
    required String queueJson,
    this.stepSequence = const Value.absent(),
    this.isRevealed = const Value.absent(),
    required String status,
    required int logicalDayKey,
    required int startedAtMs,
    required int updatedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       scopeType = Value(scopeType),
       queueJson = Value(queueJson),
       status = Value(status),
       logicalDayKey = Value(logicalDayKey),
       startedAtMs = Value(startedAtMs),
       updatedAtMs = Value(updatedAtMs);
  static Insertable<ReviewSessionRow> custom({
    Expression<String>? id,
    Expression<String>? scopeType,
    Expression<String>? deckId,
    Expression<String>? queueJson,
    Expression<int>? stepSequence,
    Expression<int>? isRevealed,
    Expression<String>? status,
    Expression<int>? logicalDayKey,
    Expression<int>? startedAtMs,
    Expression<int>? updatedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (scopeType != null) 'scope_type': scopeType,
      if (deckId != null) 'deck_id': deckId,
      if (queueJson != null) 'queue_json': queueJson,
      if (stepSequence != null) 'step_sequence': stepSequence,
      if (isRevealed != null) 'is_revealed': isRevealed,
      if (status != null) 'status': status,
      if (logicalDayKey != null) 'logical_day_key': logicalDayKey,
      if (startedAtMs != null) 'started_at_ms': startedAtMs,
      if (updatedAtMs != null) 'updated_at_ms': updatedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReviewSessionsCompanion copyWith({
    Value<String>? id,
    Value<String>? scopeType,
    Value<String?>? deckId,
    Value<String>? queueJson,
    Value<int>? stepSequence,
    Value<int>? isRevealed,
    Value<String>? status,
    Value<int>? logicalDayKey,
    Value<int>? startedAtMs,
    Value<int>? updatedAtMs,
    Value<int>? rowid,
  }) {
    return ReviewSessionsCompanion(
      id: id ?? this.id,
      scopeType: scopeType ?? this.scopeType,
      deckId: deckId ?? this.deckId,
      queueJson: queueJson ?? this.queueJson,
      stepSequence: stepSequence ?? this.stepSequence,
      isRevealed: isRevealed ?? this.isRevealed,
      status: status ?? this.status,
      logicalDayKey: logicalDayKey ?? this.logicalDayKey,
      startedAtMs: startedAtMs ?? this.startedAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (scopeType.present) {
      map['scope_type'] = Variable<String>(scopeType.value);
    }
    if (deckId.present) {
      map['deck_id'] = Variable<String>(deckId.value);
    }
    if (queueJson.present) {
      map['queue_json'] = Variable<String>(queueJson.value);
    }
    if (stepSequence.present) {
      map['step_sequence'] = Variable<int>(stepSequence.value);
    }
    if (isRevealed.present) {
      map['is_revealed'] = Variable<int>(isRevealed.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (logicalDayKey.present) {
      map['logical_day_key'] = Variable<int>(logicalDayKey.value);
    }
    if (startedAtMs.present) {
      map['started_at_ms'] = Variable<int>(startedAtMs.value);
    }
    if (updatedAtMs.present) {
      map['updated_at_ms'] = Variable<int>(updatedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewSessionsCompanion(')
          ..write('id: $id, ')
          ..write('scopeType: $scopeType, ')
          ..write('deckId: $deckId, ')
          ..write('queueJson: $queueJson, ')
          ..write('stepSequence: $stepSequence, ')
          ..write('isRevealed: $isRevealed, ')
          ..write('status: $status, ')
          ..write('logicalDayKey: $logicalDayKey, ')
          ..write('startedAtMs: $startedAtMs, ')
          ..write('updatedAtMs: $updatedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReviewLogsTable extends ReviewLogs
    with TableInfo<$ReviewLogsTable, ReviewLogRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES review_sessions (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _cardIdMeta = const VerificationMeta('cardId');
  @override
  late final GeneratedColumn<String> cardId = GeneratedColumn<String>(
    'card_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES cards (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _actionTokenMeta = const VerificationMeta(
    'actionToken',
  );
  @override
  late final GeneratedColumn<String> actionToken = GeneratedColumn<String>(
    'action_token',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _ratingMeta = const VerificationMeta('rating');
  @override
  late final GeneratedColumn<String> rating = GeneratedColumn<String>(
    'rating',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _phaseMeta = const VerificationMeta('phase');
  @override
  late final GeneratedColumn<String> phase = GeneratedColumn<String>(
    'phase',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prevStreakMeta = const VerificationMeta(
    'prevStreak',
  );
  @override
  late final GeneratedColumn<int> prevStreak = GeneratedColumn<int>(
    'prev_streak',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _newStreakMeta = const VerificationMeta(
    'newStreak',
  );
  @override
  late final GeneratedColumn<int> newStreak = GeneratedColumn<int>(
    'new_streak',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prevLearningRemainingMeta =
      const VerificationMeta('prevLearningRemaining');
  @override
  late final GeneratedColumn<int> prevLearningRemaining = GeneratedColumn<int>(
    'prev_learning_remaining',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _newLearningRemainingMeta =
      const VerificationMeta('newLearningRemaining');
  @override
  late final GeneratedColumn<int> newLearningRemaining = GeneratedColumn<int>(
    'new_learning_remaining',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scheduledDueAtMsMeta = const VerificationMeta(
    'scheduledDueAtMs',
  );
  @override
  late final GeneratedColumn<int> scheduledDueAtMs = GeneratedColumn<int>(
    'scheduled_due_at_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isPracticeMeta = const VerificationMeta(
    'isPractice',
  );
  @override
  late final GeneratedColumn<int> isPractice = GeneratedColumn<int>(
    'is_practice',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reviewedAtMsMeta = const VerificationMeta(
    'reviewedAtMs',
  );
  @override
  late final GeneratedColumn<int> reviewedAtMs = GeneratedColumn<int>(
    'reviewed_at_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    sessionId,
    cardId,
    actionToken,
    rating,
    phase,
    prevStreak,
    newStreak,
    prevLearningRemaining,
    newLearningRemaining,
    scheduledDueAtMs,
    isPractice,
    reviewedAtMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewLogRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('card_id')) {
      context.handle(
        _cardIdMeta,
        cardId.isAcceptableOrUnknown(data['card_id']!, _cardIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cardIdMeta);
    }
    if (data.containsKey('action_token')) {
      context.handle(
        _actionTokenMeta,
        actionToken.isAcceptableOrUnknown(
          data['action_token']!,
          _actionTokenMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_actionTokenMeta);
    }
    if (data.containsKey('rating')) {
      context.handle(
        _ratingMeta,
        rating.isAcceptableOrUnknown(data['rating']!, _ratingMeta),
      );
    } else if (isInserting) {
      context.missing(_ratingMeta);
    }
    if (data.containsKey('phase')) {
      context.handle(
        _phaseMeta,
        phase.isAcceptableOrUnknown(data['phase']!, _phaseMeta),
      );
    } else if (isInserting) {
      context.missing(_phaseMeta);
    }
    if (data.containsKey('prev_streak')) {
      context.handle(
        _prevStreakMeta,
        prevStreak.isAcceptableOrUnknown(data['prev_streak']!, _prevStreakMeta),
      );
    } else if (isInserting) {
      context.missing(_prevStreakMeta);
    }
    if (data.containsKey('new_streak')) {
      context.handle(
        _newStreakMeta,
        newStreak.isAcceptableOrUnknown(data['new_streak']!, _newStreakMeta),
      );
    } else if (isInserting) {
      context.missing(_newStreakMeta);
    }
    if (data.containsKey('prev_learning_remaining')) {
      context.handle(
        _prevLearningRemainingMeta,
        prevLearningRemaining.isAcceptableOrUnknown(
          data['prev_learning_remaining']!,
          _prevLearningRemainingMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_prevLearningRemainingMeta);
    }
    if (data.containsKey('new_learning_remaining')) {
      context.handle(
        _newLearningRemainingMeta,
        newLearningRemaining.isAcceptableOrUnknown(
          data['new_learning_remaining']!,
          _newLearningRemainingMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_newLearningRemainingMeta);
    }
    if (data.containsKey('scheduled_due_at_ms')) {
      context.handle(
        _scheduledDueAtMsMeta,
        scheduledDueAtMs.isAcceptableOrUnknown(
          data['scheduled_due_at_ms']!,
          _scheduledDueAtMsMeta,
        ),
      );
    }
    if (data.containsKey('is_practice')) {
      context.handle(
        _isPracticeMeta,
        isPractice.isAcceptableOrUnknown(data['is_practice']!, _isPracticeMeta),
      );
    }
    if (data.containsKey('reviewed_at_ms')) {
      context.handle(
        _reviewedAtMsMeta,
        reviewedAtMs.isAcceptableOrUnknown(
          data['reviewed_at_ms']!,
          _reviewedAtMsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_reviewedAtMsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReviewLogRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewLogRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      )!,
      cardId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}card_id'],
      )!,
      actionToken: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}action_token'],
      )!,
      rating: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rating'],
      )!,
      phase: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phase'],
      )!,
      prevStreak: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}prev_streak'],
      )!,
      newStreak: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_streak'],
      )!,
      prevLearningRemaining: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}prev_learning_remaining'],
      )!,
      newLearningRemaining: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_learning_remaining'],
      )!,
      scheduledDueAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}scheduled_due_at_ms'],
      ),
      isPractice: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}is_practice'],
      )!,
      reviewedAtMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reviewed_at_ms'],
      )!,
    );
  }

  @override
  $ReviewLogsTable createAlias(String alias) {
    return $ReviewLogsTable(attachedDatabase, alias);
  }
}

class ReviewLogRow extends DataClass implements Insertable<ReviewLogRow> {
  final String id;
  final String sessionId;
  final String cardId;
  final String actionToken;
  final String rating;
  final String phase;
  final int prevStreak;
  final int newStreak;
  final int prevLearningRemaining;
  final int newLearningRemaining;
  final int? scheduledDueAtMs;
  final int isPractice;
  final int reviewedAtMs;
  const ReviewLogRow({
    required this.id,
    required this.sessionId,
    required this.cardId,
    required this.actionToken,
    required this.rating,
    required this.phase,
    required this.prevStreak,
    required this.newStreak,
    required this.prevLearningRemaining,
    required this.newLearningRemaining,
    this.scheduledDueAtMs,
    required this.isPractice,
    required this.reviewedAtMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['session_id'] = Variable<String>(sessionId);
    map['card_id'] = Variable<String>(cardId);
    map['action_token'] = Variable<String>(actionToken);
    map['rating'] = Variable<String>(rating);
    map['phase'] = Variable<String>(phase);
    map['prev_streak'] = Variable<int>(prevStreak);
    map['new_streak'] = Variable<int>(newStreak);
    map['prev_learning_remaining'] = Variable<int>(prevLearningRemaining);
    map['new_learning_remaining'] = Variable<int>(newLearningRemaining);
    if (!nullToAbsent || scheduledDueAtMs != null) {
      map['scheduled_due_at_ms'] = Variable<int>(scheduledDueAtMs);
    }
    map['is_practice'] = Variable<int>(isPractice);
    map['reviewed_at_ms'] = Variable<int>(reviewedAtMs);
    return map;
  }

  ReviewLogsCompanion toCompanion(bool nullToAbsent) {
    return ReviewLogsCompanion(
      id: Value(id),
      sessionId: Value(sessionId),
      cardId: Value(cardId),
      actionToken: Value(actionToken),
      rating: Value(rating),
      phase: Value(phase),
      prevStreak: Value(prevStreak),
      newStreak: Value(newStreak),
      prevLearningRemaining: Value(prevLearningRemaining),
      newLearningRemaining: Value(newLearningRemaining),
      scheduledDueAtMs: scheduledDueAtMs == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledDueAtMs),
      isPractice: Value(isPractice),
      reviewedAtMs: Value(reviewedAtMs),
    );
  }

  factory ReviewLogRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewLogRow(
      id: serializer.fromJson<String>(json['id']),
      sessionId: serializer.fromJson<String>(json['sessionId']),
      cardId: serializer.fromJson<String>(json['cardId']),
      actionToken: serializer.fromJson<String>(json['actionToken']),
      rating: serializer.fromJson<String>(json['rating']),
      phase: serializer.fromJson<String>(json['phase']),
      prevStreak: serializer.fromJson<int>(json['prevStreak']),
      newStreak: serializer.fromJson<int>(json['newStreak']),
      prevLearningRemaining: serializer.fromJson<int>(
        json['prevLearningRemaining'],
      ),
      newLearningRemaining: serializer.fromJson<int>(
        json['newLearningRemaining'],
      ),
      scheduledDueAtMs: serializer.fromJson<int?>(json['scheduledDueAtMs']),
      isPractice: serializer.fromJson<int>(json['isPractice']),
      reviewedAtMs: serializer.fromJson<int>(json['reviewedAtMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'sessionId': serializer.toJson<String>(sessionId),
      'cardId': serializer.toJson<String>(cardId),
      'actionToken': serializer.toJson<String>(actionToken),
      'rating': serializer.toJson<String>(rating),
      'phase': serializer.toJson<String>(phase),
      'prevStreak': serializer.toJson<int>(prevStreak),
      'newStreak': serializer.toJson<int>(newStreak),
      'prevLearningRemaining': serializer.toJson<int>(prevLearningRemaining),
      'newLearningRemaining': serializer.toJson<int>(newLearningRemaining),
      'scheduledDueAtMs': serializer.toJson<int?>(scheduledDueAtMs),
      'isPractice': serializer.toJson<int>(isPractice),
      'reviewedAtMs': serializer.toJson<int>(reviewedAtMs),
    };
  }

  ReviewLogRow copyWith({
    String? id,
    String? sessionId,
    String? cardId,
    String? actionToken,
    String? rating,
    String? phase,
    int? prevStreak,
    int? newStreak,
    int? prevLearningRemaining,
    int? newLearningRemaining,
    Value<int?> scheduledDueAtMs = const Value.absent(),
    int? isPractice,
    int? reviewedAtMs,
  }) => ReviewLogRow(
    id: id ?? this.id,
    sessionId: sessionId ?? this.sessionId,
    cardId: cardId ?? this.cardId,
    actionToken: actionToken ?? this.actionToken,
    rating: rating ?? this.rating,
    phase: phase ?? this.phase,
    prevStreak: prevStreak ?? this.prevStreak,
    newStreak: newStreak ?? this.newStreak,
    prevLearningRemaining: prevLearningRemaining ?? this.prevLearningRemaining,
    newLearningRemaining: newLearningRemaining ?? this.newLearningRemaining,
    scheduledDueAtMs: scheduledDueAtMs.present
        ? scheduledDueAtMs.value
        : this.scheduledDueAtMs,
    isPractice: isPractice ?? this.isPractice,
    reviewedAtMs: reviewedAtMs ?? this.reviewedAtMs,
  );
  ReviewLogRow copyWithCompanion(ReviewLogsCompanion data) {
    return ReviewLogRow(
      id: data.id.present ? data.id.value : this.id,
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      cardId: data.cardId.present ? data.cardId.value : this.cardId,
      actionToken: data.actionToken.present
          ? data.actionToken.value
          : this.actionToken,
      rating: data.rating.present ? data.rating.value : this.rating,
      phase: data.phase.present ? data.phase.value : this.phase,
      prevStreak: data.prevStreak.present
          ? data.prevStreak.value
          : this.prevStreak,
      newStreak: data.newStreak.present ? data.newStreak.value : this.newStreak,
      prevLearningRemaining: data.prevLearningRemaining.present
          ? data.prevLearningRemaining.value
          : this.prevLearningRemaining,
      newLearningRemaining: data.newLearningRemaining.present
          ? data.newLearningRemaining.value
          : this.newLearningRemaining,
      scheduledDueAtMs: data.scheduledDueAtMs.present
          ? data.scheduledDueAtMs.value
          : this.scheduledDueAtMs,
      isPractice: data.isPractice.present
          ? data.isPractice.value
          : this.isPractice,
      reviewedAtMs: data.reviewedAtMs.present
          ? data.reviewedAtMs.value
          : this.reviewedAtMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLogRow(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('cardId: $cardId, ')
          ..write('actionToken: $actionToken, ')
          ..write('rating: $rating, ')
          ..write('phase: $phase, ')
          ..write('prevStreak: $prevStreak, ')
          ..write('newStreak: $newStreak, ')
          ..write('prevLearningRemaining: $prevLearningRemaining, ')
          ..write('newLearningRemaining: $newLearningRemaining, ')
          ..write('scheduledDueAtMs: $scheduledDueAtMs, ')
          ..write('isPractice: $isPractice, ')
          ..write('reviewedAtMs: $reviewedAtMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    sessionId,
    cardId,
    actionToken,
    rating,
    phase,
    prevStreak,
    newStreak,
    prevLearningRemaining,
    newLearningRemaining,
    scheduledDueAtMs,
    isPractice,
    reviewedAtMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewLogRow &&
          other.id == this.id &&
          other.sessionId == this.sessionId &&
          other.cardId == this.cardId &&
          other.actionToken == this.actionToken &&
          other.rating == this.rating &&
          other.phase == this.phase &&
          other.prevStreak == this.prevStreak &&
          other.newStreak == this.newStreak &&
          other.prevLearningRemaining == this.prevLearningRemaining &&
          other.newLearningRemaining == this.newLearningRemaining &&
          other.scheduledDueAtMs == this.scheduledDueAtMs &&
          other.isPractice == this.isPractice &&
          other.reviewedAtMs == this.reviewedAtMs);
}

class ReviewLogsCompanion extends UpdateCompanion<ReviewLogRow> {
  final Value<String> id;
  final Value<String> sessionId;
  final Value<String> cardId;
  final Value<String> actionToken;
  final Value<String> rating;
  final Value<String> phase;
  final Value<int> prevStreak;
  final Value<int> newStreak;
  final Value<int> prevLearningRemaining;
  final Value<int> newLearningRemaining;
  final Value<int?> scheduledDueAtMs;
  final Value<int> isPractice;
  final Value<int> reviewedAtMs;
  final Value<int> rowid;
  const ReviewLogsCompanion({
    this.id = const Value.absent(),
    this.sessionId = const Value.absent(),
    this.cardId = const Value.absent(),
    this.actionToken = const Value.absent(),
    this.rating = const Value.absent(),
    this.phase = const Value.absent(),
    this.prevStreak = const Value.absent(),
    this.newStreak = const Value.absent(),
    this.prevLearningRemaining = const Value.absent(),
    this.newLearningRemaining = const Value.absent(),
    this.scheduledDueAtMs = const Value.absent(),
    this.isPractice = const Value.absent(),
    this.reviewedAtMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReviewLogsCompanion.insert({
    required String id,
    required String sessionId,
    required String cardId,
    required String actionToken,
    required String rating,
    required String phase,
    required int prevStreak,
    required int newStreak,
    required int prevLearningRemaining,
    required int newLearningRemaining,
    this.scheduledDueAtMs = const Value.absent(),
    this.isPractice = const Value.absent(),
    required int reviewedAtMs,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       sessionId = Value(sessionId),
       cardId = Value(cardId),
       actionToken = Value(actionToken),
       rating = Value(rating),
       phase = Value(phase),
       prevStreak = Value(prevStreak),
       newStreak = Value(newStreak),
       prevLearningRemaining = Value(prevLearningRemaining),
       newLearningRemaining = Value(newLearningRemaining),
       reviewedAtMs = Value(reviewedAtMs);
  static Insertable<ReviewLogRow> custom({
    Expression<String>? id,
    Expression<String>? sessionId,
    Expression<String>? cardId,
    Expression<String>? actionToken,
    Expression<String>? rating,
    Expression<String>? phase,
    Expression<int>? prevStreak,
    Expression<int>? newStreak,
    Expression<int>? prevLearningRemaining,
    Expression<int>? newLearningRemaining,
    Expression<int>? scheduledDueAtMs,
    Expression<int>? isPractice,
    Expression<int>? reviewedAtMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (sessionId != null) 'session_id': sessionId,
      if (cardId != null) 'card_id': cardId,
      if (actionToken != null) 'action_token': actionToken,
      if (rating != null) 'rating': rating,
      if (phase != null) 'phase': phase,
      if (prevStreak != null) 'prev_streak': prevStreak,
      if (newStreak != null) 'new_streak': newStreak,
      if (prevLearningRemaining != null)
        'prev_learning_remaining': prevLearningRemaining,
      if (newLearningRemaining != null)
        'new_learning_remaining': newLearningRemaining,
      if (scheduledDueAtMs != null) 'scheduled_due_at_ms': scheduledDueAtMs,
      if (isPractice != null) 'is_practice': isPractice,
      if (reviewedAtMs != null) 'reviewed_at_ms': reviewedAtMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReviewLogsCompanion copyWith({
    Value<String>? id,
    Value<String>? sessionId,
    Value<String>? cardId,
    Value<String>? actionToken,
    Value<String>? rating,
    Value<String>? phase,
    Value<int>? prevStreak,
    Value<int>? newStreak,
    Value<int>? prevLearningRemaining,
    Value<int>? newLearningRemaining,
    Value<int?>? scheduledDueAtMs,
    Value<int>? isPractice,
    Value<int>? reviewedAtMs,
    Value<int>? rowid,
  }) {
    return ReviewLogsCompanion(
      id: id ?? this.id,
      sessionId: sessionId ?? this.sessionId,
      cardId: cardId ?? this.cardId,
      actionToken: actionToken ?? this.actionToken,
      rating: rating ?? this.rating,
      phase: phase ?? this.phase,
      prevStreak: prevStreak ?? this.prevStreak,
      newStreak: newStreak ?? this.newStreak,
      prevLearningRemaining:
          prevLearningRemaining ?? this.prevLearningRemaining,
      newLearningRemaining: newLearningRemaining ?? this.newLearningRemaining,
      scheduledDueAtMs: scheduledDueAtMs ?? this.scheduledDueAtMs,
      isPractice: isPractice ?? this.isPractice,
      reviewedAtMs: reviewedAtMs ?? this.reviewedAtMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (cardId.present) {
      map['card_id'] = Variable<String>(cardId.value);
    }
    if (actionToken.present) {
      map['action_token'] = Variable<String>(actionToken.value);
    }
    if (rating.present) {
      map['rating'] = Variable<String>(rating.value);
    }
    if (phase.present) {
      map['phase'] = Variable<String>(phase.value);
    }
    if (prevStreak.present) {
      map['prev_streak'] = Variable<int>(prevStreak.value);
    }
    if (newStreak.present) {
      map['new_streak'] = Variable<int>(newStreak.value);
    }
    if (prevLearningRemaining.present) {
      map['prev_learning_remaining'] = Variable<int>(
        prevLearningRemaining.value,
      );
    }
    if (newLearningRemaining.present) {
      map['new_learning_remaining'] = Variable<int>(newLearningRemaining.value);
    }
    if (scheduledDueAtMs.present) {
      map['scheduled_due_at_ms'] = Variable<int>(scheduledDueAtMs.value);
    }
    if (isPractice.present) {
      map['is_practice'] = Variable<int>(isPractice.value);
    }
    if (reviewedAtMs.present) {
      map['reviewed_at_ms'] = Variable<int>(reviewedAtMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLogsCompanion(')
          ..write('id: $id, ')
          ..write('sessionId: $sessionId, ')
          ..write('cardId: $cardId, ')
          ..write('actionToken: $actionToken, ')
          ..write('rating: $rating, ')
          ..write('phase: $phase, ')
          ..write('prevStreak: $prevStreak, ')
          ..write('newStreak: $newStreak, ')
          ..write('prevLearningRemaining: $prevLearningRemaining, ')
          ..write('newLearningRemaining: $newLearningRemaining, ')
          ..write('scheduledDueAtMs: $scheduledDueAtMs, ')
          ..write('isPractice: $isPractice, ')
          ..write('reviewedAtMs: $reviewedAtMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DecksTable decks = $DecksTable(this);
  late final $CardsTable cards = $CardsTable(this);
  late final $CardReviewStatesTable cardReviewStates = $CardReviewStatesTable(
    this,
  );
  late final $ReviewSessionsTable reviewSessions = $ReviewSessionsTable(this);
  late final $ReviewLogsTable reviewLogs = $ReviewLogsTable(this);
  late final Index idxDecksSortOrder = Index(
    'idx_decks_sort_order',
    'CREATE INDEX idx_decks_sort_order ON decks (sort_order, created_at_ms)',
  );
  late final Index idxDecksName = Index(
    'idx_decks_name',
    'CREATE INDEX idx_decks_name ON decks (name)',
  );
  late final Index idxCardsDeckOrder = Index(
    'idx_cards_deck_order',
    'CREATE INDEX idx_cards_deck_order ON cards (deck_id, sort_order)',
  );
  late final Index idxCardsDeckFrontNorm = Index(
    'idx_cards_deck_front_norm',
    'CREATE INDEX idx_cards_deck_front_norm ON cards (deck_id, front_norm)',
  );
  late final Index idxReviewStatesDueAt = Index(
    'idx_review_states_due_at',
    'CREATE INDEX idx_review_states_due_at ON card_review_states (due_at_ms)',
  );
  late final Index idxReviewStatesLearning = Index(
    'idx_review_states_learning',
    'CREATE INDEX idx_review_states_learning ON card_review_states (learning_remaining)',
  );
  late final Index idxReviewSessionsStatus = Index(
    'idx_review_sessions_status',
    'CREATE INDEX idx_review_sessions_status ON review_sessions (status, updated_at_ms DESC)',
  );
  late final Index uqReviewSessionsSingleActive = Index(
    'uq_review_sessions_single_active',
    'CREATE UNIQUE INDEX uq_review_sessions_single_active ON review_sessions (status) WHERE status = \'active\'',
  );
  late final Index idxReviewLogsReviewedAt = Index(
    'idx_review_logs_reviewed_at',
    'CREATE INDEX idx_review_logs_reviewed_at ON review_logs (reviewed_at_ms)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    decks,
    cards,
    cardReviewStates,
    reviewSessions,
    reviewLogs,
    idxDecksSortOrder,
    idxDecksName,
    idxCardsDeckOrder,
    idxCardsDeckFrontNorm,
    idxReviewStatesDueAt,
    idxReviewStatesLearning,
    idxReviewSessionsStatus,
    uqReviewSessionsSingleActive,
    idxReviewLogsReviewedAt,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'decks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('cards', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cards',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('card_review_states', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'decks',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('review_sessions', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'review_sessions',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('review_logs', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'cards',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('review_logs', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$DecksTableCreateCompanionBuilder = DecksCompanion Function({
  required String id,
  required String name,
  Value<String> description,
  Value<int> sortOrder,
  required int createdAtMs,
  required int updatedAtMs,
  Value<int> rowid,
});
typedef $$DecksTableUpdateCompanionBuilder = DecksCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String> description,
  Value<int> sortOrder,
  Value<int> createdAtMs,
  Value<int> updatedAtMs,
  Value<int> rowid,
});

final class $$DecksTableReferences
    extends BaseReferences<_$AppDatabase, $DecksTable, DeckRow> {
  $$DecksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$CardsTable, List<CardRow>> _cardsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.cards,
    aliasName: 'decks__id__cards__deck_id',
  );

  $$CardsTableProcessedTableManager get cardsRefs {
    final manager = $$CardsTableTableManager(
      $_db,
      $_db.cards,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_cardsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReviewSessionsTable, List<ReviewSessionRow>>
  _reviewSessionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reviewSessions,
    aliasName: 'decks__id__review_sessions__deck_id',
  );

  $$ReviewSessionsTableProcessedTableManager get reviewSessionsRefs {
    final manager = $$ReviewSessionsTableTableManager(
      $_db,
      $_db.reviewSessions,
    ).filter((f) => f.deckId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_reviewSessionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$DecksTableFilterComposer extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> cardsRefs(
    Expression<bool> Function($$CardsTableFilterComposer f) f,
  ) {
    final $$CardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableFilterComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> reviewSessionsRefs(
    Expression<bool> Function($$ReviewSessionsTableFilterComposer f) f,
  ) {
    final $$ReviewSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableFilterComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableOrderingComposer
    extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DecksTableAnnotationComposer
    extends Composer<_$AppDatabase, $DecksTable> {
  $$DecksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  Expression<T> cardsRefs<T extends Object>(
    Expression<T> Function($$CardsTableAnnotationComposer a) f,
  ) {
    final $$CardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableAnnotationComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> reviewSessionsRefs<T extends Object>(
    Expression<T> Function($$ReviewSessionsTableAnnotationComposer a) f,
  ) {
    final $$ReviewSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.deckId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$DecksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DecksTable,
          DeckRow,
          $$DecksTableFilterComposer,
          $$DecksTableOrderingComposer,
          $$DecksTableAnnotationComposer,
          $$DecksTableCreateCompanionBuilder,
          $$DecksTableUpdateCompanionBuilder,
          (DeckRow, $$DecksTableReferences),
          DeckRow,
          PrefetchHooks Function({bool cardsRefs, bool reviewSessionsRefs})
        > {
  $$DecksTableTableManager(_$AppDatabase db, $DecksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DecksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DecksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DecksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DecksCompanion(
                id: id,
                name: name,
                description: description,
                sortOrder: sortOrder,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String> description = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                required int createdAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => DecksCompanion.insert(
                id: id,
                name: name,
                description: description,
                sortOrder: sortOrder,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$DecksTable, DeckRow>(table),
                  $$DecksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({cardsRefs = false, reviewSessionsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (cardsRefs) db.cards,
                    if (reviewSessionsRefs) db.reviewSessions,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (cardsRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          CardRow,
                          $CardsTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._cardsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(db, table, p0).cardsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                      if (reviewSessionsRefs)
                        await $_getPrefetchedDataByColumns<
                          DeckRow,
                          $DecksTable,
                          ReviewSessionRow,
                          $ReviewSessionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$DecksTableReferences
                              ._reviewSessionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$DecksTableReferences(
                                db,
                                table,
                                p0,
                              ).reviewSessionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'deck_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$DecksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DecksTable,
      DeckRow,
      $$DecksTableFilterComposer,
      $$DecksTableOrderingComposer,
      $$DecksTableAnnotationComposer,
      $$DecksTableCreateCompanionBuilder,
      $$DecksTableUpdateCompanionBuilder,
      (DeckRow, $$DecksTableReferences),
      DeckRow,
      PrefetchHooks Function({bool cardsRefs, bool reviewSessionsRefs})
    >;
typedef $$CardsTableCreateCompanionBuilder = CardsCompanion Function({
  required String id,
  required String deckId,
  required String front,
  required String back,
  Value<String> tagsJson,
  required String frontNorm,
  required int sortOrder,
  required int createdAtMs,
  required int updatedAtMs,
  Value<int> rowid,
});
typedef $$CardsTableUpdateCompanionBuilder = CardsCompanion Function({
  Value<String> id,
  Value<String> deckId,
  Value<String> front,
  Value<String> back,
  Value<String> tagsJson,
  Value<String> frontNorm,
  Value<int> sortOrder,
  Value<int> createdAtMs,
  Value<int> updatedAtMs,
  Value<int> rowid,
});

final class $$CardsTableReferences
    extends BaseReferences<_$AppDatabase, $CardsTable, CardRow> {
  $$CardsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('cards__deck_id__decks__id');

  $$DecksTableProcessedTableManager get deckId {
    final $_column = $_itemColumn<String>('deck_id')!;

    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$CardReviewStatesTable, List<CardReviewStateRow>>
  _cardReviewStatesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.cardReviewStates,
    aliasName: 'cards__id__card_review_states__card_id',
  );

  $$CardReviewStatesTableProcessedTableManager get cardReviewStatesRefs {
    final manager = $$CardReviewStatesTableTableManager(
      $_db,
      $_db.cardReviewStates,
    ).filter((f) => f.cardId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _cardReviewStatesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReviewLogsTable, List<ReviewLogRow>>
  _reviewLogsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reviewLogs,
    aliasName: 'cards__id__review_logs__card_id',
  );

  $$ReviewLogsTableProcessedTableManager get reviewLogsRefs {
    final manager = $$ReviewLogsTableTableManager(
      $_db,
      $_db.reviewLogs,
    ).filter((f) => f.cardId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_reviewLogsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$CardsTableFilterComposer extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get front => $composableBuilder(
    column: $table.front,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get back => $composableBuilder(
    column: $table.back,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get frontNorm => $composableBuilder(
    column: $table.frontNorm,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> cardReviewStatesRefs(
    Expression<bool> Function($$CardReviewStatesTableFilterComposer f) f,
  ) {
    final $$CardReviewStatesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cardReviewStates,
      getReferencedColumn: (t) => t.cardId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardReviewStatesTableFilterComposer(
            $db: $db,
            $table: $db.cardReviewStates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> reviewLogsRefs(
    Expression<bool> Function($$ReviewLogsTableFilterComposer f) f,
  ) {
    final $$ReviewLogsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.cardId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableFilterComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CardsTableOrderingComposer
    extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get front => $composableBuilder(
    column: $table.front,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get back => $composableBuilder(
    column: $table.back,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tagsJson => $composableBuilder(
    column: $table.tagsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get frontNorm => $composableBuilder(
    column: $table.frontNorm,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CardsTable> {
  $$CardsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get front =>
      $composableBuilder(column: $table.front, builder: (column) => column);

  GeneratedColumn<String> get back =>
      $composableBuilder(column: $table.back, builder: (column) => column);

  GeneratedColumn<String> get tagsJson =>
      $composableBuilder(column: $table.tagsJson, builder: (column) => column);

  GeneratedColumn<String> get frontNorm =>
      $composableBuilder(column: $table.frontNorm, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get createdAtMs => $composableBuilder(
    column: $table.createdAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> cardReviewStatesRefs<T extends Object>(
    Expression<T> Function($$CardReviewStatesTableAnnotationComposer a) f,
  ) {
    final $$CardReviewStatesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.cardReviewStates,
      getReferencedColumn: (t) => t.cardId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardReviewStatesTableAnnotationComposer(
            $db: $db,
            $table: $db.cardReviewStates,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> reviewLogsRefs<T extends Object>(
    Expression<T> Function($$ReviewLogsTableAnnotationComposer a) f,
  ) {
    final $$ReviewLogsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.cardId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$CardsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CardsTable,
          CardRow,
          $$CardsTableFilterComposer,
          $$CardsTableOrderingComposer,
          $$CardsTableAnnotationComposer,
          $$CardsTableCreateCompanionBuilder,
          $$CardsTableUpdateCompanionBuilder,
          (CardRow, $$CardsTableReferences),
          CardRow,
          PrefetchHooks Function({
            bool deckId,
            bool cardReviewStatesRefs,
            bool reviewLogsRefs,
          })
        > {
  $$CardsTableTableManager(_$AppDatabase db, $CardsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CardsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CardsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CardsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> deckId = const Value.absent(),
                Value<String> front = const Value.absent(),
                Value<String> back = const Value.absent(),
                Value<String> tagsJson = const Value.absent(),
                Value<String> frontNorm = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> createdAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CardsCompanion(
                id: id,
                deckId: deckId,
                front: front,
                back: back,
                tagsJson: tagsJson,
                frontNorm: frontNorm,
                sortOrder: sortOrder,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String deckId,
                required String front,
                required String back,
                Value<String> tagsJson = const Value.absent(),
                required String frontNorm,
                required int sortOrder,
                required int createdAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => CardsCompanion.insert(
                id: id,
                deckId: deckId,
                front: front,
                back: back,
                tagsJson: tagsJson,
                frontNorm: frontNorm,
                sortOrder: sortOrder,
                createdAtMs: createdAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CardsTable, CardRow>(table),
                  $$CardsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                deckId = false,
                cardReviewStatesRefs = false,
                reviewLogsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (cardReviewStatesRefs) db.cardReviewStates,
                    if (reviewLogsRefs) db.reviewLogs,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (deckId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.deckId,
                            referencedTable: $$CardsTableReferences
                                ._deckIdTable(db),
                            referencedColumn: $$CardsTableReferences
                                ._deckIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (cardReviewStatesRefs)
                        await $_getPrefetchedDataByColumns<
                          CardRow,
                          $CardsTable,
                          CardReviewStateRow,
                          $CardReviewStatesTable
                        >(
                          currentTable: table,
                          referencedTable: $$CardsTableReferences
                              ._cardReviewStatesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CardsTableReferences(
                                db,
                                table,
                                p0,
                              ).cardReviewStatesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'card_id',
                          typedResults: items,
                        ),
                      if (reviewLogsRefs)
                        await $_getPrefetchedDataByColumns<
                          CardRow,
                          $CardsTable,
                          ReviewLogRow,
                          $ReviewLogsTable
                        >(
                          currentTable: table,
                          referencedTable: $$CardsTableReferences
                              ._reviewLogsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$CardsTableReferences(
                                db,
                                table,
                                p0,
                              ).reviewLogsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'card_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$CardsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CardsTable,
      CardRow,
      $$CardsTableFilterComposer,
      $$CardsTableOrderingComposer,
      $$CardsTableAnnotationComposer,
      $$CardsTableCreateCompanionBuilder,
      $$CardsTableUpdateCompanionBuilder,
      (CardRow, $$CardsTableReferences),
      CardRow,
      PrefetchHooks Function({
        bool deckId,
        bool cardReviewStatesRefs,
        bool reviewLogsRefs,
      })
    >;
typedef $$CardReviewStatesTableCreateCompanionBuilder =
    CardReviewStatesCompanion Function({
      required String cardId,
      Value<int> streak,
      Value<int> intervalDays,
      required int dueAtMs,
      Value<int> learningRemaining,
      Value<int?> learningDayKey,
      required int lastReviewedAtMs,
      Value<int> totalReviews,
      Value<int> lapseCount,
      Value<int> rowid,
    });
typedef $$CardReviewStatesTableUpdateCompanionBuilder =
    CardReviewStatesCompanion Function({
      Value<String> cardId,
      Value<int> streak,
      Value<int> intervalDays,
      Value<int> dueAtMs,
      Value<int> learningRemaining,
      Value<int?> learningDayKey,
      Value<int> lastReviewedAtMs,
      Value<int> totalReviews,
      Value<int> lapseCount,
      Value<int> rowid,
    });

final class $$CardReviewStatesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $CardReviewStatesTable,
          CardReviewStateRow
        > {
  $$CardReviewStatesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $CardsTable _cardIdTable(_$AppDatabase db) =>
      db.cards.createAlias('card_review_states__card_id__cards__id');

  $$CardsTableProcessedTableManager get cardId {
    final $_column = $_itemColumn<String>('card_id')!;

    final manager = $$CardsTableTableManager(
      $_db,
      $_db.cards,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_cardIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$CardReviewStatesTableFilterComposer
    extends Composer<_$AppDatabase, $CardReviewStatesTable> {
  $$CardReviewStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get streak => $composableBuilder(
    column: $table.streak,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueAtMs => $composableBuilder(
    column: $table.dueAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get learningRemaining => $composableBuilder(
    column: $table.learningRemaining,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get learningDayKey => $composableBuilder(
    column: $table.learningDayKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReviewedAtMs => $composableBuilder(
    column: $table.lastReviewedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get totalReviews => $composableBuilder(
    column: $table.totalReviews,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => ColumnFilters(column),
  );

  $$CardsTableFilterComposer get cardId {
    final $$CardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableFilterComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardReviewStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $CardReviewStatesTable> {
  $$CardReviewStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get streak => $composableBuilder(
    column: $table.streak,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueAtMs => $composableBuilder(
    column: $table.dueAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get learningRemaining => $composableBuilder(
    column: $table.learningRemaining,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get learningDayKey => $composableBuilder(
    column: $table.learningDayKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReviewedAtMs => $composableBuilder(
    column: $table.lastReviewedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get totalReviews => $composableBuilder(
    column: $table.totalReviews,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => ColumnOrderings(column),
  );

  $$CardsTableOrderingComposer get cardId {
    final $$CardsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableOrderingComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardReviewStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CardReviewStatesTable> {
  $$CardReviewStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get streak =>
      $composableBuilder(column: $table.streak, builder: (column) => column);

  GeneratedColumn<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueAtMs =>
      $composableBuilder(column: $table.dueAtMs, builder: (column) => column);

  GeneratedColumn<int> get learningRemaining => $composableBuilder(
    column: $table.learningRemaining,
    builder: (column) => column,
  );

  GeneratedColumn<int> get learningDayKey => $composableBuilder(
    column: $table.learningDayKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReviewedAtMs => $composableBuilder(
    column: $table.lastReviewedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get totalReviews => $composableBuilder(
    column: $table.totalReviews,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lapseCount => $composableBuilder(
    column: $table.lapseCount,
    builder: (column) => column,
  );

  $$CardsTableAnnotationComposer get cardId {
    final $$CardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableAnnotationComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CardReviewStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CardReviewStatesTable,
          CardReviewStateRow,
          $$CardReviewStatesTableFilterComposer,
          $$CardReviewStatesTableOrderingComposer,
          $$CardReviewStatesTableAnnotationComposer,
          $$CardReviewStatesTableCreateCompanionBuilder,
          $$CardReviewStatesTableUpdateCompanionBuilder,
          (CardReviewStateRow, $$CardReviewStatesTableReferences),
          CardReviewStateRow,
          PrefetchHooks Function({bool cardId})
        > {
  $$CardReviewStatesTableTableManager(
    _$AppDatabase db,
    $CardReviewStatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CardReviewStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CardReviewStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CardReviewStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> cardId = const Value.absent(),
                Value<int> streak = const Value.absent(),
                Value<int> intervalDays = const Value.absent(),
                Value<int> dueAtMs = const Value.absent(),
                Value<int> learningRemaining = const Value.absent(),
                Value<int?> learningDayKey = const Value.absent(),
                Value<int> lastReviewedAtMs = const Value.absent(),
                Value<int> totalReviews = const Value.absent(),
                Value<int> lapseCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CardReviewStatesCompanion(
                cardId: cardId,
                streak: streak,
                intervalDays: intervalDays,
                dueAtMs: dueAtMs,
                learningRemaining: learningRemaining,
                learningDayKey: learningDayKey,
                lastReviewedAtMs: lastReviewedAtMs,
                totalReviews: totalReviews,
                lapseCount: lapseCount,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String cardId,
                Value<int> streak = const Value.absent(),
                Value<int> intervalDays = const Value.absent(),
                required int dueAtMs,
                Value<int> learningRemaining = const Value.absent(),
                Value<int?> learningDayKey = const Value.absent(),
                required int lastReviewedAtMs,
                Value<int> totalReviews = const Value.absent(),
                Value<int> lapseCount = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CardReviewStatesCompanion.insert(
                cardId: cardId,
                streak: streak,
                intervalDays: intervalDays,
                dueAtMs: dueAtMs,
                learningRemaining: learningRemaining,
                learningDayKey: learningDayKey,
                lastReviewedAtMs: lastReviewedAtMs,
                totalReviews: totalReviews,
                lapseCount: lapseCount,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CardReviewStatesTable, CardReviewStateRow>(
                    table,
                  ),
                  $$CardReviewStatesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({cardId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (cardId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.cardId,
                        referencedTable: $$CardReviewStatesTableReferences
                            ._cardIdTable(db),
                        referencedColumn: $$CardReviewStatesTableReferences
                            ._cardIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$CardReviewStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CardReviewStatesTable,
      CardReviewStateRow,
      $$CardReviewStatesTableFilterComposer,
      $$CardReviewStatesTableOrderingComposer,
      $$CardReviewStatesTableAnnotationComposer,
      $$CardReviewStatesTableCreateCompanionBuilder,
      $$CardReviewStatesTableUpdateCompanionBuilder,
      (CardReviewStateRow, $$CardReviewStatesTableReferences),
      CardReviewStateRow,
      PrefetchHooks Function({bool cardId})
    >;
typedef $$ReviewSessionsTableCreateCompanionBuilder =
    ReviewSessionsCompanion Function({
      required String id,
      required String scopeType,
      Value<String?> deckId,
      required String queueJson,
      Value<int> stepSequence,
      Value<int> isRevealed,
      required String status,
      required int logicalDayKey,
      required int startedAtMs,
      required int updatedAtMs,
      Value<int> rowid,
    });
typedef $$ReviewSessionsTableUpdateCompanionBuilder =
    ReviewSessionsCompanion Function({
      Value<String> id,
      Value<String> scopeType,
      Value<String?> deckId,
      Value<String> queueJson,
      Value<int> stepSequence,
      Value<int> isRevealed,
      Value<String> status,
      Value<int> logicalDayKey,
      Value<int> startedAtMs,
      Value<int> updatedAtMs,
      Value<int> rowid,
    });

final class $$ReviewSessionsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ReviewSessionsTable, ReviewSessionRow> {
  $$ReviewSessionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $DecksTable _deckIdTable(_$AppDatabase db) =>
      db.decks.createAlias('review_sessions__deck_id__decks__id');

  $$DecksTableProcessedTableManager? get deckId {
    final $_column = $_itemColumn<String>('deck_id');
    if ($_column == null) return null;
    final manager = $$DecksTableTableManager(
      $_db,
      $_db.decks,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_deckIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$ReviewLogsTable, List<ReviewLogRow>>
  _reviewLogsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reviewLogs,
    aliasName: 'review_sessions__id__review_logs__session_id',
  );

  $$ReviewLogsTableProcessedTableManager get reviewLogsRefs {
    final manager = $$ReviewLogsTableTableManager(
      $_db,
      $_db.reviewLogs,
    ).filter((f) => f.sessionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_reviewLogsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ReviewSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scopeType => $composableBuilder(
    column: $table.scopeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get queueJson => $composableBuilder(
    column: $table.queueJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get stepSequence => $composableBuilder(
    column: $table.stepSequence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isRevealed => $composableBuilder(
    column: $table.isRevealed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get logicalDayKey => $composableBuilder(
    column: $table.logicalDayKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$DecksTableFilterComposer get deckId {
    final $$DecksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableFilterComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> reviewLogsRefs(
    Expression<bool> Function($$ReviewLogsTableFilterComposer f) f,
  ) {
    final $$ReviewLogsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableFilterComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ReviewSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scopeType => $composableBuilder(
    column: $table.scopeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get queueJson => $composableBuilder(
    column: $table.queueJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get stepSequence => $composableBuilder(
    column: $table.stepSequence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isRevealed => $composableBuilder(
    column: $table.isRevealed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get logicalDayKey => $composableBuilder(
    column: $table.logicalDayKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$DecksTableOrderingComposer get deckId {
    final $$DecksTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableOrderingComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewSessionsTable> {
  $$ReviewSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get scopeType =>
      $composableBuilder(column: $table.scopeType, builder: (column) => column);

  GeneratedColumn<String> get queueJson =>
      $composableBuilder(column: $table.queueJson, builder: (column) => column);

  GeneratedColumn<int> get stepSequence => $composableBuilder(
    column: $table.stepSequence,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isRevealed => $composableBuilder(
    column: $table.isRevealed,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get logicalDayKey => $composableBuilder(
    column: $table.logicalDayKey,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startedAtMs => $composableBuilder(
    column: $table.startedAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAtMs => $composableBuilder(
    column: $table.updatedAtMs,
    builder: (column) => column,
  );

  $$DecksTableAnnotationComposer get deckId {
    final $$DecksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.deckId,
      referencedTable: $db.decks,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$DecksTableAnnotationComposer(
            $db: $db,
            $table: $db.decks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> reviewLogsRefs<T extends Object>(
    Expression<T> Function($$ReviewLogsTableAnnotationComposer a) f,
  ) {
    final $$ReviewLogsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ReviewSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewSessionsTable,
          ReviewSessionRow,
          $$ReviewSessionsTableFilterComposer,
          $$ReviewSessionsTableOrderingComposer,
          $$ReviewSessionsTableAnnotationComposer,
          $$ReviewSessionsTableCreateCompanionBuilder,
          $$ReviewSessionsTableUpdateCompanionBuilder,
          (ReviewSessionRow, $$ReviewSessionsTableReferences),
          ReviewSessionRow,
          PrefetchHooks Function({bool deckId, bool reviewLogsRefs})
        > {
  $$ReviewSessionsTableTableManager(
    _$AppDatabase db,
    $ReviewSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> scopeType = const Value.absent(),
                Value<String?> deckId = const Value.absent(),
                Value<String> queueJson = const Value.absent(),
                Value<int> stepSequence = const Value.absent(),
                Value<int> isRevealed = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> logicalDayKey = const Value.absent(),
                Value<int> startedAtMs = const Value.absent(),
                Value<int> updatedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewSessionsCompanion(
                id: id,
                scopeType: scopeType,
                deckId: deckId,
                queueJson: queueJson,
                stepSequence: stepSequence,
                isRevealed: isRevealed,
                status: status,
                logicalDayKey: logicalDayKey,
                startedAtMs: startedAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String scopeType,
                Value<String?> deckId = const Value.absent(),
                required String queueJson,
                Value<int> stepSequence = const Value.absent(),
                Value<int> isRevealed = const Value.absent(),
                required String status,
                required int logicalDayKey,
                required int startedAtMs,
                required int updatedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => ReviewSessionsCompanion.insert(
                id: id,
                scopeType: scopeType,
                deckId: deckId,
                queueJson: queueJson,
                stepSequence: stepSequence,
                isRevealed: isRevealed,
                status: status,
                logicalDayKey: logicalDayKey,
                startedAtMs: startedAtMs,
                updatedAtMs: updatedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReviewSessionsTable, ReviewSessionRow>(table),
                  $$ReviewSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({deckId = false, reviewLogsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (reviewLogsRefs) db.reviewLogs],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (deckId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.deckId,
                        referencedTable: $$ReviewSessionsTableReferences
                            ._deckIdTable(db),
                        referencedColumn: $$ReviewSessionsTableReferences
                            ._deckIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (reviewLogsRefs)
                    await $_getPrefetchedDataByColumns<
                      ReviewSessionRow,
                      $ReviewSessionsTable,
                      ReviewLogRow,
                      $ReviewLogsTable
                    >(
                      currentTable: table,
                      referencedTable: $$ReviewSessionsTableReferences
                          ._reviewLogsRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ReviewSessionsTableReferences(
                            db,
                            table,
                            p0,
                          ).reviewLogsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'session_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ReviewSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewSessionsTable,
      ReviewSessionRow,
      $$ReviewSessionsTableFilterComposer,
      $$ReviewSessionsTableOrderingComposer,
      $$ReviewSessionsTableAnnotationComposer,
      $$ReviewSessionsTableCreateCompanionBuilder,
      $$ReviewSessionsTableUpdateCompanionBuilder,
      (ReviewSessionRow, $$ReviewSessionsTableReferences),
      ReviewSessionRow,
      PrefetchHooks Function({bool deckId, bool reviewLogsRefs})
    >;
typedef $$ReviewLogsTableCreateCompanionBuilder = ReviewLogsCompanion Function({
  required String id,
  required String sessionId,
  required String cardId,
  required String actionToken,
  required String rating,
  required String phase,
  required int prevStreak,
  required int newStreak,
  required int prevLearningRemaining,
  required int newLearningRemaining,
  Value<int?> scheduledDueAtMs,
  Value<int> isPractice,
  required int reviewedAtMs,
  Value<int> rowid,
});
typedef $$ReviewLogsTableUpdateCompanionBuilder = ReviewLogsCompanion Function({
  Value<String> id,
  Value<String> sessionId,
  Value<String> cardId,
  Value<String> actionToken,
  Value<String> rating,
  Value<String> phase,
  Value<int> prevStreak,
  Value<int> newStreak,
  Value<int> prevLearningRemaining,
  Value<int> newLearningRemaining,
  Value<int?> scheduledDueAtMs,
  Value<int> isPractice,
  Value<int> reviewedAtMs,
  Value<int> rowid,
});

final class $$ReviewLogsTableReferences
    extends BaseReferences<_$AppDatabase, $ReviewLogsTable, ReviewLogRow> {
  $$ReviewLogsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ReviewSessionsTable _sessionIdTable(_$AppDatabase db) => db
      .reviewSessions
      .createAlias('review_logs__session_id__review_sessions__id');

  $$ReviewSessionsTableProcessedTableManager get sessionId {
    final $_column = $_itemColumn<String>('session_id')!;

    final manager = $$ReviewSessionsTableTableManager(
      $_db,
      $_db.reviewSessions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sessionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $CardsTable _cardIdTable(_$AppDatabase db) =>
      db.cards.createAlias('review_logs__card_id__cards__id');

  $$CardsTableProcessedTableManager get cardId {
    final $_column = $_itemColumn<String>('card_id')!;

    final manager = $$CardsTableTableManager(
      $_db,
      $_db.cards,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_cardIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReviewLogsTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get actionToken => $composableBuilder(
    column: $table.actionToken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phase => $composableBuilder(
    column: $table.phase,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get prevStreak => $composableBuilder(
    column: $table.prevStreak,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newStreak => $composableBuilder(
    column: $table.newStreak,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get prevLearningRemaining => $composableBuilder(
    column: $table.prevLearningRemaining,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newLearningRemaining => $composableBuilder(
    column: $table.newLearningRemaining,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get scheduledDueAtMs => $composableBuilder(
    column: $table.scheduledDueAtMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get isPractice => $composableBuilder(
    column: $table.isPractice,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewedAtMs => $composableBuilder(
    column: $table.reviewedAtMs,
    builder: (column) => ColumnFilters(column),
  );

  $$ReviewSessionsTableFilterComposer get sessionId {
    final $$ReviewSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableFilterComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CardsTableFilterComposer get cardId {
    final $$CardsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableFilterComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get actionToken => $composableBuilder(
    column: $table.actionToken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get rating => $composableBuilder(
    column: $table.rating,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phase => $composableBuilder(
    column: $table.phase,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get prevStreak => $composableBuilder(
    column: $table.prevStreak,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newStreak => $composableBuilder(
    column: $table.newStreak,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get prevLearningRemaining => $composableBuilder(
    column: $table.prevLearningRemaining,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newLearningRemaining => $composableBuilder(
    column: $table.newLearningRemaining,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get scheduledDueAtMs => $composableBuilder(
    column: $table.scheduledDueAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get isPractice => $composableBuilder(
    column: $table.isPractice,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewedAtMs => $composableBuilder(
    column: $table.reviewedAtMs,
    builder: (column) => ColumnOrderings(column),
  );

  $$ReviewSessionsTableOrderingComposer get sessionId {
    final $$ReviewSessionsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableOrderingComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CardsTableOrderingComposer get cardId {
    final $$CardsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableOrderingComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get actionToken => $composableBuilder(
    column: $table.actionToken,
    builder: (column) => column,
  );

  GeneratedColumn<String> get rating =>
      $composableBuilder(column: $table.rating, builder: (column) => column);

  GeneratedColumn<String> get phase =>
      $composableBuilder(column: $table.phase, builder: (column) => column);

  GeneratedColumn<int> get prevStreak => $composableBuilder(
    column: $table.prevStreak,
    builder: (column) => column,
  );

  GeneratedColumn<int> get newStreak =>
      $composableBuilder(column: $table.newStreak, builder: (column) => column);

  GeneratedColumn<int> get prevLearningRemaining => $composableBuilder(
    column: $table.prevLearningRemaining,
    builder: (column) => column,
  );

  GeneratedColumn<int> get newLearningRemaining => $composableBuilder(
    column: $table.newLearningRemaining,
    builder: (column) => column,
  );

  GeneratedColumn<int> get scheduledDueAtMs => $composableBuilder(
    column: $table.scheduledDueAtMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get isPractice => $composableBuilder(
    column: $table.isPractice,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reviewedAtMs => $composableBuilder(
    column: $table.reviewedAtMs,
    builder: (column) => column,
  );

  $$ReviewSessionsTableAnnotationComposer get sessionId {
    final $$ReviewSessionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.reviewSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewSessionsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$CardsTableAnnotationComposer get cardId {
    final $$CardsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.cardId,
      referencedTable: $db.cards,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CardsTableAnnotationComposer(
            $db: $db,
            $table: $db.cards,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewLogsTable,
          ReviewLogRow,
          $$ReviewLogsTableFilterComposer,
          $$ReviewLogsTableOrderingComposer,
          $$ReviewLogsTableAnnotationComposer,
          $$ReviewLogsTableCreateCompanionBuilder,
          $$ReviewLogsTableUpdateCompanionBuilder,
          (ReviewLogRow, $$ReviewLogsTableReferences),
          ReviewLogRow,
          PrefetchHooks Function({bool sessionId, bool cardId})
        > {
  $$ReviewLogsTableTableManager(_$AppDatabase db, $ReviewLogsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> sessionId = const Value.absent(),
                Value<String> cardId = const Value.absent(),
                Value<String> actionToken = const Value.absent(),
                Value<String> rating = const Value.absent(),
                Value<String> phase = const Value.absent(),
                Value<int> prevStreak = const Value.absent(),
                Value<int> newStreak = const Value.absent(),
                Value<int> prevLearningRemaining = const Value.absent(),
                Value<int> newLearningRemaining = const Value.absent(),
                Value<int?> scheduledDueAtMs = const Value.absent(),
                Value<int> isPractice = const Value.absent(),
                Value<int> reviewedAtMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewLogsCompanion(
                id: id,
                sessionId: sessionId,
                cardId: cardId,
                actionToken: actionToken,
                rating: rating,
                phase: phase,
                prevStreak: prevStreak,
                newStreak: newStreak,
                prevLearningRemaining: prevLearningRemaining,
                newLearningRemaining: newLearningRemaining,
                scheduledDueAtMs: scheduledDueAtMs,
                isPractice: isPractice,
                reviewedAtMs: reviewedAtMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String sessionId,
                required String cardId,
                required String actionToken,
                required String rating,
                required String phase,
                required int prevStreak,
                required int newStreak,
                required int prevLearningRemaining,
                required int newLearningRemaining,
                Value<int?> scheduledDueAtMs = const Value.absent(),
                Value<int> isPractice = const Value.absent(),
                required int reviewedAtMs,
                Value<int> rowid = const Value.absent(),
              }) => ReviewLogsCompanion.insert(
                id: id,
                sessionId: sessionId,
                cardId: cardId,
                actionToken: actionToken,
                rating: rating,
                phase: phase,
                prevStreak: prevStreak,
                newStreak: newStreak,
                prevLearningRemaining: prevLearningRemaining,
                newLearningRemaining: newLearningRemaining,
                scheduledDueAtMs: scheduledDueAtMs,
                isPractice: isPractice,
                reviewedAtMs: reviewedAtMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ReviewLogsTable, ReviewLogRow>(table),
                  $$ReviewLogsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionId = false, cardId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (sessionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sessionId,
                        referencedTable: $$ReviewLogsTableReferences
                            ._sessionIdTable(db),
                        referencedColumn: $$ReviewLogsTableReferences
                            ._sessionIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (cardId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.cardId,
                        referencedTable: $$ReviewLogsTableReferences
                            ._cardIdTable(db),
                        referencedColumn: $$ReviewLogsTableReferences
                            ._cardIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReviewLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewLogsTable,
      ReviewLogRow,
      $$ReviewLogsTableFilterComposer,
      $$ReviewLogsTableOrderingComposer,
      $$ReviewLogsTableAnnotationComposer,
      $$ReviewLogsTableCreateCompanionBuilder,
      $$ReviewLogsTableUpdateCompanionBuilder,
      (ReviewLogRow, $$ReviewLogsTableReferences),
      ReviewLogRow,
      PrefetchHooks Function({bool sessionId, bool cardId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DecksTableTableManager get decks =>
      $$DecksTableTableManager(_db, _db.decks);
  $$CardsTableTableManager get cards =>
      $$CardsTableTableManager(_db, _db.cards);
  $$CardReviewStatesTableTableManager get cardReviewStates =>
      $$CardReviewStatesTableTableManager(_db, _db.cardReviewStates);
  $$ReviewSessionsTableTableManager get reviewSessions =>
      $$ReviewSessionsTableTableManager(_db, _db.reviewSessions);
  $$ReviewLogsTableTableManager get reviewLogs =>
      $$ReviewLogsTableTableManager(_db, _db.reviewLogs);
}
