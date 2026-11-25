/// The columns of the bulk import CSV (A8.4), in the order of the template.
/// The header row is required; the order in a real file is free.
const List<String> bulkColumns = [
  'file',
  'internal_title',
  'kind',
  'era',
  'region',
  'country_code',
  'year_min',
  'year_max',
  'lat',
  'lng',
  'acceptance_radius_km',
  'location_label_tr',
  'location_label_en',
  'result_title_tr',
  'result_title_en',
  'source_url',
  'source_name',
  'author',
  'license',
  'ai_model',
  'ai_generated_on',
  'ai_prompt',
  'ai_check_clothing',
  'ai_check_architecture',
  'ai_check_objects_text',
  'hint1_title_tr',
  'hint1_body_tr',
  'hint1_title_en',
  'hint1_body_en',
  'hint2_title_tr',
  'hint2_body_tr',
  'hint2_title_en',
  'hint2_body_en',
  'hint3_title_tr',
  'hint3_body_tr',
  'hint3_title_en',
  'hint3_body_en',
  'story_tr',
  'story_en',
  'story_source_url',
  'theme_tags',
  'notes',
];

/// Read and thrown away (a free comment column).
const String bulkNotesColumn = 'notes';

/// At most this many rows and files per import (the server lets an admin
/// reserve 60 uploads an hour).
const int bulkMaxItems = 100;

/// Header cells compared trimmed and in lower case.
String normalizeColumn(String raw) => raw.trim().toLowerCase();
