enum QcFormLayout {
  checklist,
  matrix,
  keyValue,
  repeatingTable,
}

class QcFieldDef {
  const QcFieldDef(
    this.key,
    this.label, {
    this.hint = '',
    this.options = const [],
    this.multiline = false,
  });

  final String key;
  final String label;
  final String hint;
  final List<String> options;
  final bool multiline;
}

class QcRowDef {
  const QcRowDef(this.key, this.label, {this.section = ''});

  final String key;
  final String label;
  final String section;
}

class QcDailyFormDef {
  const QcDailyFormDef({
    required this.id,
    required this.docCode,
    required this.title,
    required this.category,
    required this.subtitle,
    required this.layout,
    this.headerFields = const [],
    this.statusColumns = const [],
    this.statusOptions = const ['OK', 'NOT OK'],
    this.includeObservation = true,
    this.includeCorrectiveAction = true,
    this.observationLabel = 'Observation',
    this.actionLabel = 'Corrective Action',
    this.rows = const [],
    this.tableColumns = const [],
    this.initialRows = const [],
    this.allowAddRow = false,
    this.footerFields = const [
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('verified_by', 'Verified By'),
    ],
  });

  final String id;
  final String docCode;
  final String title;
  final String category;
  final String subtitle;
  final QcFormLayout layout;
  final List<QcFieldDef> headerFields;
  final List<QcFieldDef> statusColumns;
  final List<String> statusOptions;
  final bool includeObservation;
  final bool includeCorrectiveAction;
  final String observationLabel;
  final String actionLabel;
  final List<QcRowDef> rows;
  final List<QcFieldDef> tableColumns;
  final List<Map<String, String>> initialRows;
  final bool allowAddRow;
  final List<QcFieldDef> footerFields;

  ({int completed, int total}) calculateProgress(Map<String, dynamic> payload) {
    int total = 0;
    int completed = 0;

    bool isFilled(Object? v) => v != null && v.toString().trim().isNotEmpty;

    for (final field in headerFields) {
      total++;
      if (isFilled(payload['header_${field.key}'])) completed++;
    }

    switch (layout) {
      case QcFormLayout.checklist:
        final cols = statusColumns.isEmpty
            ? [const QcFieldDef('status', 'Status')]
            : statusColumns;
        for (final row in rows) {
          for (final col in cols) {
            total++;
            if (isFilled(payload['row_${row.key}_${col.key}'])) completed++;
          }
        }
        break;
      case QcFormLayout.matrix:
        for (final row in rows) {
          total++;
          final hasAnyObs = [1, 2, 3, 4, 5].any(
            (i) => isFilled(payload['row_${row.key}_obs_$i']),
          );
          if (hasAnyObs) completed++;
        }
        break;
      case QcFormLayout.keyValue:
        for (final row in rows) {
          total++;
          if (isFilled(payload['row_${row.key}_obs'])) completed++;
        }
        break;
      case QcFormLayout.repeatingTable:
        final rawRows = payload['table_rows'];
        final list = rawRows is List ? rawRows : const [];
        final minRows = initialRows.isNotEmpty ? initialRows.length : 1;
        total += minRows;
        for (var i = 0; i < list.length && i < minRows; i++) {
          final r = list[i];
          if (r is Map &&
              tableColumns.any((c) => c.key != 'sl_no' && isFilled(r[c.key]))) {
            completed++;
          }
        }
        if (list.length > minRows) {
          for (var i = minRows; i < list.length; i++) {
            final r = list[i];
            if (r is Map &&
                tableColumns.any((c) => c.key != 'sl_no' && isFilled(r[c.key]))) {
              total++;
              completed++;
            }
          }
        }
        break;
    }

    for (final field in footerFields) {
      total++;
      if (isFilled(payload['footer_${field.key}'])) completed++;
    }

    return (completed: completed, total: total);
  }
}

const List<String> qcDailyCategories = [
  'All',
  'Checklists',
  'Process & Product',
  'Hygiene & Sanitation',
  'Lab & Microbiology',
  'Logistics & Damage',
];

final List<QcDailyFormDef> qcDailyForms = [
  // 1. Raw Material Storage Checklist (CIN/RMS/06)
  QcDailyFormDef(
    id: 'raw_material_storage',
    docCode: 'CIN/RMS/06',
    title: 'Raw Material Storage Checklist',
    category: 'Checklists',
    subtitle: '19-point raw material storage & allergen inspection',
    layout: QcFormLayout.checklist,
    headerFields: const [
      QcFieldDef('shift_time', 'Shift / Time', hint: 'e.g. Morning / 08:30 AM'),
    ],
    statusColumns: const [QcFieldDef('status', 'Status')],
    statusOptions: const ['OK', 'NOT OK'],
    rows: const [
      QcRowDef('1', 'Is storage area is neat & clean, free of debris, empty boxes or other refuse?'),
      QcRowDef('2', 'Is storage area is maintained dry, well ventilated & well lighted?'),
      QcRowDef('3', 'Any scaling of wall paint is observed?'),
      QcRowDef('4', 'Any pest infestation evident?'),
      QcRowDef('5', 'Is stored raw materials are covered properly?'),
      QcRowDef('6', 'Whether proper traceability and product identification on place.'),
      QcRowDef('7', 'Is raw material arranged, used on FIFO & FEFO basis?'),
      QcRowDef('8', 'Condition of product packaging/ sealing.'),
      QcRowDef('9', 'Is raw materials are stacked properly (heavy cartons, glass jars stored on lower shelves)?'),
      QcRowDef('10', 'Raw materials are stored 6 inches above the ground & away from the wall on sound pallets wherever applicable.'),
      QcRowDef('11', 'Chemicals & cleaning supplies are stored away from food & other food related supplies (packaging material etc.) under lock and key.'),
      QcRowDef('12', 'Veg. & non-veg. products (if any) are kept physically separate or stored in different containers/racks/compartments.'),
      QcRowDef('13', 'Is allergen containing products are stored separately & any mix-up between allergen & non-allergen products is avoided?'),
      QcRowDef('14', 'Any risk for cross-contamination evident?'),
      QcRowDef('15', 'Specific tools/utensils allocated for handling of allergen & non-allergen products?'),
      QcRowDef('16', 'Any spillages in the area?'),
      QcRowDef('17', 'Are raw materials kept separately with proper labelling (name, MFG. Date & EXP. Date)?'),
      QcRowDef('18', 'Is storage area is securely locked?'),
      QcRowDef('19', 'Routine cleaning and sanitation schedule followed?'),
    ],
  ),

  // 2. Product Description (PRODUCT DESCRIPTION UPDATED.xlsx)
  QcDailyFormDef(
    id: 'product_description',
    docCode: 'QC/PD/01',
    title: 'Product Description',
    category: 'Process & Product',
    subtitle: 'Physical, chemical properties & standard HACCP procedure',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('product_name', 'Product Name'),
      QcFieldDef('dimension', 'Dimension'),
      QcFieldDef('weight', 'Weight'),
      QcFieldDef('thickness', 'Thickness'),
      QcFieldDef('colour', 'Colour'),
      QcFieldDef('softness', 'Softness'),
      QcFieldDef('fermentation', 'Fermentation'),
      QcFieldDef('ph', 'pH'),
      QcFieldDef('oil_temp_steaming', 'Oil Temp / Steaming Time'),
      QcFieldDef('haccp_verified', 'Standard HACCP Procedure', options: ['YES', 'NO']),
    ],
    tableColumns: const [
      QcFieldDef('procedure', 'Procedure'),
      QcFieldDef('quality', 'Quality'),
      QcFieldDef('remarks', 'Remarks'),
    ],
    initialRows: const [
      {'procedure': '', 'quality': '', 'remarks': ''},
      {'procedure': '', 'quality': '', 'remarks': ''},
      {'procedure': '', 'quality': '', 'remarks': ''},
    ],
    allowAddRow: true,
    footerFields: const [
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('verified_by', 'Verified By'),
    ],
  ),

  // 3. Online Process Monitoring Checklist (CIN/OPM/019)
  QcDailyFormDef(
    id: 'online_process_monitoring',
    docCode: 'CIN/OPM/019',
    title: 'Online Process Monitoring Checklist',
    category: 'Process & Product',
    subtitle: '5-observation production line parameters & deviations',
    layout: QcFormLayout.matrix,
    headerFields: const [
      QcFieldDef('shift', 'Shift', hint: 'Day / Night / Shift A'),
    ],
    rows: const [
      QcRowDef('time_of_check', 'Time Of Check', section: 'General'),
      QcRowDef('product_name', 'Product Name', section: 'General'),
      QcRowDef('raw_materials_condition', 'Raw Materials Condition', section: 'General'),
      QcRowDef('raw_material_batch', 'Raw Material Batch Number', section: 'General'),
      QcRowDef('ingredients_ratio', 'Ingredients & Ratio Checked', section: 'General'),
      QcRowDef('no_of_batch', 'No. of Batch', section: 'General'),
      QcRowDef('qty_per_batch', 'Quantity Per Batch', section: 'General'),
      QcRowDef('mixing_grinding_steaming', 'Mixing / Grinding / Steaming Checked', section: 'PRE-PROCESSING'),
      QcRowDef('pre_qty', 'Quantity', section: 'PRE-PROCESSING'),
      QcRowDef('pre_time', 'Time', section: 'PRE-PROCESSING'),
      QcRowDef('pre_temp', 'Temperature', section: 'PRE-PROCESSING'),
      QcRowDef('pre_product_condition', 'Pre-processed Product Condition', section: 'PRE-PROCESSING'),
      QcRowDef('water_temp', 'Water Temperature', section: 'PRE-PROCESSING'),
      QcRowDef('dough_batter_temp', 'Dough / Batter Temperature', section: 'PRE-PROCESSING'),
      QcRowDef('fermentation_start', 'Fermentation Start Time', section: 'PRE-PROCESSING'),
      QcRowDef('fermentation_end', 'Fermentation End Time', section: 'PRE-PROCESSING'),
      QcRowDef('filling_ratio', 'Filling Preparation Ratio', section: 'PROCESSING'),
      QcRowDef('ingredient_condition', 'Ingredient Condition', section: 'PROCESSING'),
      QcRowDef('traceability_date', 'Traceability Date', section: 'PROCESSING'),
      QcRowDef('filling_cooking_time', 'Filling Cooking Time', section: 'PROCESSING'),
      QcRowDef('proc_temp', 'Temperature', section: 'PROCESSING'),
      QcRowDef('sensory_pass_fail', 'Sensory Pass/Fail', section: 'PROCESSING'),
      QcRowDef('ball_weight', 'Ball Weight', section: 'PROCESSING'),
      QcRowDef('filling_weight', 'Filling Weight', section: 'PROCESSING'),
      QcRowDef('cooking_method', 'Method of Cooking', section: 'PROCESSING'),
      QcRowDef('cooking_temp', 'Cooking Temperature', section: 'PROCESSING'),
      QcRowDef('cooking_time', 'Cooking Time', section: 'PROCESSING'),
      QcRowDef('product_temp', 'Product Temperature', section: 'PROCESSING'),
      QcRowDef('colour', 'Colour', section: 'SENSORY EVALUATION'),
      QcRowDef('appearance', 'Appearance', section: 'SENSORY EVALUATION'),
      QcRowDef('aroma', 'Aroma', section: 'SENSORY EVALUATION'),
      QcRowDef('texture', 'Texture', section: 'SENSORY EVALUATION'),
      QcRowDef('taste', 'Taste', section: 'SENSORY EVALUATION'),
      QcRowDef('per_piece_weight', 'Per Piece Weight', section: 'SENSORY EVALUATION'),
      QcRowDef('oil_batter_pickup', 'Pick-up % of Oil / Batter', section: 'SENSORY EVALUATION'),
      QcRowDef('eval_pass_fail', 'Pass / Fail', section: 'SENSORY EVALUATION'),
      QcRowDef('dim_length', 'Length', section: 'DIMENSION'),
      QcRowDef('dim_width', 'Width', section: 'DIMENSION'),
      QcRowDef('dim_diameter', 'Diameter', section: 'DIMENSION'),
      QcRowDef('dim_thickness', 'Thickness', section: 'DIMENSION'),
      QcRowDef('additional_obs', 'Additional Observation', section: 'DIMENSION'),
      QcRowDef('overall_acceptability', 'Overall Acceptability', section: 'DIMENSION'),
      QcRowDef('precooling_time', 'Pre-cooling Time', section: 'DIMENSION'),
      QcRowDef('brand_name', 'Brand Name', section: 'PACKING'),
      QcRowDef('country_name', 'Country Name', section: 'PACKING'),
      QcRowDef('batch_number', 'Batch Number', section: 'PACKING'),
      QcRowDef('dev_raw_material', 'Raw Material Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_preprocessing', 'Pre-processing Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_processing', 'Processing Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_sensory', 'Sensory Evaluation Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_product_spec', 'Product Spec. Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_packing', 'Packing Deviation', section: 'ANY DEVIATION'),
    ],
    footerFields: const [
      QcFieldDef('specify_deviation', 'Specify Deviation', multiline: true),
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('verified_by', 'Verified By'),
    ],
  ),

  // 4. Curry Process Monitoring Checklist (CIN/CPM/34)
  QcDailyFormDef(
    id: 'curry_process_monitoring',
    docCode: 'CIN/CPM/34',
    title: 'Curry Process Monitoring Checklist',
    category: 'Process & Product',
    subtitle: '5-observation curry line, packing & blast freezing log',
    layout: QcFormLayout.matrix,
    headerFields: const [
      QcFieldDef('shift', 'Shift'),
    ],
    rows: const [
      QcRowDef('time_of_check', 'Time Of Check', section: 'RAW MATERIAL'),
      QcRowDef('product_name', 'Product Name', section: 'RAW MATERIAL'),
      QcRowDef('raw_materials_condition', 'Raw Materials Condition', section: 'RAW MATERIAL'),
      QcRowDef('ingredients_ratio', 'Ingredients & Ratio Checked', section: 'RAW MATERIAL'),
      QcRowDef('qty_per_batch', 'Quantity Per Batch', section: 'RAW MATERIAL'),
      QcRowDef('washing_checked', 'Washing of Raw Materials Checked', section: 'PRE-PROCESSING'),
      QcRowDef('pre_qty', 'Quantity', section: 'PRE-PROCESSING'),
      QcRowDef('pre_time', 'Time', section: 'PRE-PROCESSING'),
      QcRowDef('cutting_size', 'Cutting Size of Raw Materials', section: 'PRE-PROCESSING'),
      QcRowDef('pre_condition', 'Pre-processed Product Condition', section: 'PRE-PROCESSING'),
      QcRowDef('ing_condition', 'Ingredient Condition', section: 'PROCESSING'),
      QcRowDef('traceability_date', 'Traceability Date', section: 'PROCESSING'),
      QcRowDef('proc_temp', 'Temperature', section: 'PROCESSING'),
      QcRowDef('cooking_method', 'Method of Cooking', section: 'PROCESSING'),
      QcRowDef('cooking_temp', 'Cooking Temperature', section: 'PROCESSING'),
      QcRowDef('cooking_time', 'Cooking Time', section: 'PROCESSING'),
      QcRowDef('product_temp', 'Product Temperature', section: 'PROCESSING'),
      QcRowDef('colour', 'Colour', section: 'SENSORY EVALUATION'),
      QcRowDef('appearance', 'Appearance', section: 'SENSORY EVALUATION'),
      QcRowDef('aroma', 'Aroma', section: 'SENSORY EVALUATION'),
      QcRowDef('texture', 'Texture / Consistency', section: 'SENSORY EVALUATION'),
      QcRowDef('taste', 'Taste', section: 'SENSORY EVALUATION'),
      QcRowDef('pass_fail', 'Pass / Fail', section: 'SENSORY EVALUATION'),
      QcRowDef('starting_time', 'Starting Time', section: 'PACKING'),
      QcRowDef('ending_time', 'Ending Time', section: 'PACKING'),
      QcRowDef('cooled_before_packing', 'Is Product Cooled Before Packing?', section: 'PACKING'),
      QcRowDef('brand_name', 'Brand Name', section: 'PACKING'),
      QcRowDef('country_name', 'Country Name', section: 'PACKING'),
      QcRowDef('packing_weight', 'Packing Weight', section: 'PACKING'),
      QcRowDef('batch_number', 'Batch Number', section: 'PACKING'),
      QcRowDef('chiller_in_time', 'Chiller In Time', section: 'FREEZING'),
      QcRowDef('blast_in_time', 'Blast Freezer In Time', section: 'FREEZING'),
      QcRowDef('blast_end_time', 'Blast Freezing Ending Time', section: 'FREEZING'),
      QcRowDef('total_blast_time', 'Total Blast Freezing Time', section: 'FREEZING'),
      QcRowDef('freeze_product_temp', 'Product Temperature', section: 'FREEZING'),
      QcRowDef('cold_storage_in_time', 'Cold Storage In Time', section: 'FREEZING'),
      QcRowDef('dev_raw_material', 'Raw Material Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_preprocessing', 'Pre-processing Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_processing', 'Processing Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_sensory', 'Sensory Evaluation Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_packing', 'Packing Deviation', section: 'ANY DEVIATION'),
      QcRowDef('dev_freezing', 'Freezing Deviation', section: 'ANY DEVIATION'),
    ],
    footerFields: const [
      QcFieldDef('specify_deviation', 'Specify Deviation', multiline: true),
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('verified_by', 'Verified By'),
    ],
  ),

  // 5. Sensory Evaluation Log After Blasting (CIN/SEL/017)
  QcDailyFormDef(
    id: 'sensory_evaluation',
    docCode: 'CIN/SEL/017',
    title: 'Sensory Evaluation After Blasting',
    category: 'Process & Product',
    subtitle: '15-parameter post-blasting sensory evaluation log',
    layout: QcFormLayout.keyValue,
    headerFields: const [
      QcFieldDef('shift_time', 'Shift / Time'),
    ],
    observationLabel: 'Observation',
    actionLabel: 'Corrective Action',
    rows: const [
      QcRowDef('1', 'Product name'),
      QcRowDef('2', 'Production date'),
      QcRowDef('3', 'Brand name & Country'),
      QcRowDef('4', 'Batch number'),
      QcRowDef('5', 'Packing weight'),
      QcRowDef('6', 'Sample weight'),
      QcRowDef('7', 'Product temperature'),
      QcRowDef('8', 'Method of testing (Microwave / Air frying / Thawing / Boiling)'),
      QcRowDef('9', 'Time of testing'),
      QcRowDef('10', 'Appearance'),
      QcRowDef('11', 'Color'),
      QcRowDef('12', 'Aroma'),
      QcRowDef('13', 'Taste'),
      QcRowDef('14', 'Texture'),
      QcRowDef('15', 'Overall acceptability'),
    ],
    footerFields: const [
      QcFieldDef('meets_export_standards', 'Meets Exporting Standards?', options: ['YES', 'NO']),
      QcFieldDef('comments', 'Comments', multiline: true),
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('approved_by', 'Approved By'),
    ],
  ),

  // 6. Labelling and Metal Detection Checklist (CIN/LMD/014)
  QcDailyFormDef(
    id: 'labelling_metal_detection',
    docCode: 'CIN/LMD/014',
    title: 'Labelling & Metal Detection Checklist',
    category: 'Process & Product',
    subtitle: 'Packaging labels, allergen declaration & metal detector checks',
    layout: QcFormLayout.keyValue,
    headerFields: const [
      QcFieldDef('time', 'Time'),
    ],
    includeCorrectiveAction: false,
    observationLabel: 'Observation / Reading',
    rows: const [
      QcRowDef('product_name', 'Product Name'),
      QcRowDef('brand_country', 'Brand & Country'),
      QcRowDef('batch_no', 'B No.'),
      QcRowDef('packing_type', 'Type of Packing'),
      QcRowDef('duplex_count', 'No. of Duplex/Pouch'),
      QcRowDef('duplex_weight', 'Weight of Duplex/Pouch'),
      QcRowDef('carton_weight', 'Weight of Carton'),
      QcRowDef('allergen_decl', 'Allergen Declaration'),
      QcRowDef('ingredients_label', 'Ingredients Labelling'),
      QcRowDef('nutritional_facts', 'Nutritional Facts'),
      QcRowDef('metal_ferrous', 'Metal Detection - Ferrous'),
      QcRowDef('metal_non_ferrous', 'Metal Detection - Non-Ferrous'),
      QcRowDef('metal_ss', 'Metal Detection - S.S'),
      QcRowDef('storage_direction', 'Storage Direction'),
      QcRowDef('cooking_instruction', 'Cooking Instruction'),
      QcRowDef('product_temp', 'Product Temperature'),
      QcRowDef('overall_packing', 'Overall Packing'),
      QcRowDef('any_deviation', 'Any Deviation'),
    ],
  ),

  // 7. Personnel Hygiene Checklist (CIN/PH/02)
  QcDailyFormDef(
    id: 'personnel_hygiene',
    docCode: 'CIN/PH/02',
    title: 'Personnel Hygiene Checklist',
    category: 'Hygiene & Sanitation',
    subtitle: '19-point food handler hygiene across Break 1, 2 & 3',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('break_1', 'Break 1'),
      QcFieldDef('break_2', 'Break 2'),
      QcFieldDef('break_3', 'Break 3'),
    ],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Food handlers are using foot-dip (100 ppm Chlorine) while entering into the production area.'),
      QcRowDef('2', 'Food handlers wash hands under foot operated taps with hand wash and water before handling food, after using toilet/blowing nose/sneezing, rejoining work after break, after working with raw materials.'),
      QcRowDef('3', 'Is employees using liquid soap & hand sanitizer during hand washing?'),
      QcRowDef('4', 'Is hands are dried using towel / hand drier?'),
      QcRowDef('5', 'Is employees wears clean & proper clothing?'),
      QcRowDef('6', 'Is Fingernails of all employees are trimmed, clean & unpolished?'),
      QcRowDef('7', 'Is employees are wearing clean aprons?'),
      QcRowDef('8', 'Employees wears head covers while handling food?'),
      QcRowDef('9', 'Separate footwear are used during food handling.'),
      QcRowDef('10', 'All jewellery/threads/wrist watch/Cosmetics are not worn before entering to production area / handling food.'),
      QcRowDef('11', 'Employees wears clean food-grade disposable hand gloves.'),
      QcRowDef('12', 'Open sores, cuts or bandages on hands are completely covered while handling food.'),
      QcRowDef('13', 'Is employees have any objectionable body odour including strong deodorants & perfumes?'),
      QcRowDef('14', 'Cloths and other items are kept out of kitchen & storage area.'),
      QcRowDef('15', 'Personal hygiene messages are displayed on prominent places.'),
      QcRowDef('16', 'Is employees dry their hands or wipe their face with apron or uniform?'),
      QcRowDef('17', 'Ensure no smoking, spitting, tobacco chewing in food handling, service, storage, washing areas.'),
      QcRowDef('18', 'Staff members handling food are free from any infectious disease, eczema, acne, open wounds to the head, neck, hands or arms.'),
      QcRowDef('19', 'Whether health check-up of food handlers is conducted.'),
    ],
  ),

  // 8. Pre-Operative Checklist (CIN/POR/03)
  QcDailyFormDef(
    id: 'pre_operative_checklist',
    docCode: 'CIN/POR/03',
    title: 'Pre-Operative Checklist',
    category: 'Checklists',
    subtitle: '22-point pre-start inspection for Line 1, Line 2, Line 3 & Packing',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('line_1', 'Line 1'),
      QcFieldDef('line_2', 'Line 2'),
      QcFieldDef('line_3', 'Line 3'),
      QcFieldDef('packing_cold', 'Packing & Cold'),
    ],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Is walls and floors are cleaned & disinfected (200ppm Chlorine) before starting work.'),
      QcRowDef('2', 'Tables, equipments (grinders, weighing balances, dough mixing machines etc.) are cleaned & disinfected before use.'),
      QcRowDef('3', 'Clean hand wash-basin is provided (one for 20 users).'),
      QcRowDef('4', 'Hand wash, hand dryer, sanitizer and adequate water supply is available for proper handwashing.'),
      QcRowDef('5', 'Hand washing area is kept clean at all times.'),
      QcRowDef('6', 'Floors are free from stagnation of water & accumulation of food waste, dirt, grease or other visible hazardous matters.'),
      QcRowDef('7', 'Adequate number of waste bins are provided & properly labelled (separate for biodegradable and non-biodegradable).'),
      QcRowDef('8', 'Pathways are free from loose mud, cracks, holes etc. clean and well maintained.'),
      QcRowDef('9', 'Presence of rodents, any kind of pests & insects.'),
      QcRowDef('10', 'Adequate lighting facilities are provided in the storage, pre-processing, processing, packing & cold storage area.'),
      QcRowDef('11', 'Cooking utensils, cutlery & crockery are clean, disinfected & not broken/chipped.'),
      QcRowDef('12', 'Cooking utensils, cutlery & crockery are made of food grade material.'),
      QcRowDef('13', 'Is sink of adequate size & running water supply is available for washing utensils / equipments.'),
      QcRowDef('14', 'Utensils are not wiped with aprons, soiled cloths, unclean towels, or hands.'),
      QcRowDef('15', 'Presence of leftover foods in any production area?'),
      QcRowDef('16', 'Is cutting boards and knives are cleaned & disinfected before use?'),
      QcRowDef('17', 'Production area is free from any objectionable odour?'),
      QcRowDef('18', 'Gas lines in the production area are leak-proof.'),
      QcRowDef('19', 'No cross contamination between cooked and uncooked food.'),
      QcRowDef('20', 'Mats in this area are clean and dry.'),
      QcRowDef('21', 'Is pest control equipments working properly?'),
      QcRowDef('22', 'Cold storage, Chiller and Blast freezer compressor are functioning properly and proper temperature is maintained.'),
    ],
  ),

  // 9. Plant Hygiene (PLANT HYGEINE.xlsx)
  QcDailyFormDef(
    id: 'plant_hygiene',
    docCode: 'QC/PH/01',
    title: 'Daily Plant Hygiene',
    category: 'Hygiene & Sanitation',
    subtitle: 'Morning & Afternoon hygiene status across 13 plant areas',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('morning', 'Morning'),
      QcFieldDef('afternoon', 'Afternoon'),
    ],
    statusOptions: const ['OK', 'NOT OK'],
    includeObservation: false,
    actionLabel: 'Remarks',
    rows: const [
      QcRowDef('cold_room', 'Cold Room'),
      QcRowDef('anti_room', 'Anti Room'),
      QcRowDef('chill_room', 'Chill Room'),
      QcRowDef('blast_room', 'Blast Room'),
      QcRowDef('packing_room', 'Packing Room'),
      QcRowDef('first_kitchen', '1st Kitchen'),
      QcRowDef('second_kitchen', '2nd Kitchen'),
      QcRowDef('coconut_room', 'Coconut Room'),
      QcRowDef('baking_room', 'Baking Room'),
      QcRowDef('store', 'Store'),
      QcRowDef('tapioca_room', 'Tapioca Room'),
      QcRowDef('shallots', 'Shallots'),
      QcRowDef('veg_storage', 'Veg. Storage Area'),
    ],
    footerFields: const [
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('qc_in_charge', 'QC In Charge'),
    ],
  ),

  // 10. Establishment Environment Hygiene Checklist (CIN/EHC/014)
  QcDailyFormDef(
    id: 'environment_monitoring',
    docCode: 'CIN/EHC/014',
    title: 'Environment Monitoring Checklist',
    category: 'Hygiene & Sanitation',
    subtitle: '14-point establishment environment hygiene inspection',
    layout: QcFormLayout.checklist,
    headerFields: const [
      QcFieldDef('shift_time', 'Shift / Time'),
    ],
    statusColumns: const [QcFieldDef('status', 'Yes / No')],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Is outside premises of the establishment neat & clean?'),
      QcRowDef('2', 'Any pest infestation observed?'),
      QcRowDef('3', 'Floors are free from stagnation of water & accumulation of food waste, dirt, grease or other visible hazardous matters.'),
      QcRowDef('4', 'Floors & walls are free from loose mud, cracks, holes etc. clean and well maintained.'),
      QcRowDef('5', 'Is ceilings and roofs are well maintained?'),
      QcRowDef('6', 'Is the establishment premises is free from any objectionable odour?'),
      QcRowDef('7', 'Pest control equipments are working properly?'),
      QcRowDef('8', 'Any scaling of wall paint is observed?'),
      QcRowDef('9', 'Is daily cleaning and sanitation schedule followed?'),
      QcRowDef('10', 'Any unnecessary items kept in the premises?'),
      QcRowDef('11', 'Waste bins are kept in place?'),
      QcRowDef('12', 'Any maintenance needed?'),
      QcRowDef('13', 'Outside electrical area is kept neat & clean?'),
      QcRowDef('14', 'Establishment well & its premises kept clean and the condition of the well water is good?'),
    ],
  ),

  // 11. Printing Area Hygiene Checklist (CIN/EHC/015)
  QcDailyFormDef(
    id: 'printing_area_hygiene',
    docCode: 'CIN/EHC/015',
    title: 'Printing Area Hygiene Checklist',
    category: 'Hygiene & Sanitation',
    subtitle: '11-point printing & packaging storage hygiene checklist',
    layout: QcFormLayout.checklist,
    headerFields: const [
      QcFieldDef('shift_time', 'Shift / Time'),
    ],
    statusColumns: const [QcFieldDef('status', 'Yes / No')],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Is the printing premises neat & clean?'),
      QcRowDef('2', 'Any pest infestation observed?'),
      QcRowDef('3', 'Any unnecessary items kept in the premises?'),
      QcRowDef('4', 'All packing materials are stored properly?'),
      QcRowDef('5', 'Waste bins are kept in place?'),
      QcRowDef('6', 'Is daily cleaning and sanitation schedule followed?'),
      QcRowDef('7', 'Is the printing premises is free from any objectionable odour?'),
      QcRowDef('8', 'Is condition of packaging material good?'),
      QcRowDef('9', 'Is printing area is maintained dry, well ventilated & well lighted?'),
      QcRowDef('10', 'Is printing area is securely locked?'),
      QcRowDef('11', 'Any maintenance needed?'),
    ],
  ),

  // 12. Personnel Hygiene Checklist (Printing Area) (CIN/PH/07)
  QcDailyFormDef(
    id: 'personnel_hygiene_printing',
    docCode: 'CIN/PH/07',
    title: 'Personnel Hygiene (Printing Area)',
    category: 'Hygiene & Sanitation',
    subtitle: '12-point printing area staff hygiene across Break 1, 2 & 3',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('break_1', 'Break 1'),
      QcFieldDef('break_2', 'Break 2'),
      QcFieldDef('break_3', 'Break 3'),
    ],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Staffs are sanitizing hands before starting work, after using toilet/blowing nose/sneezing, rejoining work after break.'),
      QcRowDef('2', 'Is employees wears clean & proper clothing?'),
      QcRowDef('3', 'Is Fingernails of all employees are trimmed, clean & unpolished?'),
      QcRowDef('4', 'Employees wears head covers while handling packing materials?'),
      QcRowDef('5', 'Employees mask while handling packing materials?'),
      QcRowDef('6', 'All jewellery/threads/wrist watch/Cosmetics are not worn before entering to printing area / handling packing materials.'),
      QcRowDef('7', 'Open sores, cuts or bandages on hands are completely covered while handling packing materials.'),
      QcRowDef('8', 'Is employees have any objectionable body odour including strong deodorants & perfumes?'),
      QcRowDef('9', 'Cloths and other personnel belongings are kept out of the printing area.'),
      QcRowDef('10', 'Personal hygiene messages are displayed on prominent places.'),
      QcRowDef('11', 'Staff members handling food are free from any infectious disease, eczema, acne, open wounds to the head, neck, hands or arms.'),
      QcRowDef('12', 'Ensure no smoking, spitting, tobacco chewing in food handling, service, storage, washing areas.'),
    ],
  ),

  // 13. Chiller / Freezer / Refrigerator Storage Checklist (CIN/FCR/03)
  QcDailyFormDef(
    id: 'chiller_freezer_checklist',
    docCode: 'CIN/FCR/03',
    title: 'Chiller & Freezer Checklist',
    category: 'Checklists',
    subtitle: '11-point Freezer, Chiller & Refrigerator storage inspection',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('freezer', 'Freezer'),
      QcFieldDef('chiller', 'Chiller'),
      QcFieldDef('refrigerator', 'Refrigerator'),
    ],
    statusOptions: const ['YES', 'NO'],
    rows: const [
      QcRowDef('1', 'Is the storage condition is neat & clean?'),
      QcRowDef('2', 'Is the freezer / chiller / refrigerator are working properly?'),
      QcRowDef('3', 'Proper temperatures are maintained for chillers & for freezers.'),
      QcRowDef('4', 'Freezers, refrigerators, chillers is not over stuffed with food products.'),
      QcRowDef('5', 'All foods are properly wrapped, labelled & dated.'),
      QcRowDef('6', 'Perishable products (milk, butter etc.) are stored in refrigerator at temperature of 5°C or below.'),
      QcRowDef('7', 'Products with strong odours are kept covered in refrigerator.'),
      QcRowDef('8', 'Is FIFO (first in-first out) and FEFO (first expired-first out) being followed?'),
      QcRowDef('9', 'All products are labelled with name & date (expiry date / manufacturing date).'),
      QcRowDef('10', 'An effective cleaning is done on daily basis.'),
      QcRowDef('11', 'The products are kept in a manner to avoid cross-contamination.'),
    ],
  ),

  // 14. Sanitation Checklist (CIN/SC/22)
  QcDailyFormDef(
    id: 'sanitation_checklist',
    docCode: 'CIN/SC/22',
    title: 'Sanitation Checklist',
    category: 'Hygiene & Sanitation',
    subtitle: '20-area sanitation log for Break 1, Break 2 & Break 3',
    layout: QcFormLayout.checklist,
    statusColumns: const [
      QcFieldDef('break_1', 'Break 1'),
      QcFieldDef('break_2', 'Break 2'),
      QcFieldDef('break_3', 'Break 3'),
    ],
    statusOptions: const ['OK', 'NOT OK'],
    includeObservation: true,
    observationLabel: 'Cleaned By',
    rows: const [
      QcRowDef('1st_kitchen', '1st KITCHEN'),
      QcRowDef('2nd_kitchen', '2nd KITCHEN'),
      QcRowDef('tapioca_room', 'TAPIOCA ROOM'),
      QcRowDef('coconut_room', 'COCONUT ROOM'),
      QcRowDef('baking_room', 'BAKING ROOM'),
      QcRowDef('dry_packing_room', 'DRY PACKING ROOM'),
      QcRowDef('store_room', 'STORE ROOM'),
      QcRowDef('grinding_area', 'GRINDING AREA'),
      QcRowDef('curry_area', 'CURRY AREA'),
      QcRowDef('passage', 'PASSAGE'),
      QcRowDef('stair', 'STAIR'),
      QcRowDef('shallots_area', 'SHALLOTS AREA'),
      QcRowDef('veg_storage', 'VEGETABLE STORAGE AREA'),
      QcRowDef('packing_room', 'PACKING ROOM'),
      QcRowDef('chiller_room', 'CHILLER ROOM'),
      QcRowDef('antiroom', 'ANTIROOM'),
      QcRowDef('utility_area', 'UTILITY AREA'),
      QcRowDef('supervisor_area', 'SUPERVISOR AREA'),
      QcRowDef('pulverizer_area', 'PULVERIZER / ROASTING AREA'),
      QcRowDef('first_aid_room', 'FIRST AID ROOM'),
    ],
  ),

  // 15. Pest Control Checklist (CIN/PC/012)
  QcDailyFormDef(
    id: 'pest_control_checklist',
    docCode: 'CIN/PC/012',
    title: 'Pest Control Checklist',
    category: 'Checklists',
    subtitle: 'Rodent stations (RB1–RB6, RG1–RG3) & Fly catchers (FC1–FC10)',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('operator_name', 'Name of Operator'),
      QcFieldDef('time_in', 'Time In'),
      QcFieldDef('time_out', 'Time Out'),
    ],
    tableColumns: const [
      QcFieldDef('station_no', 'Station No.'),
      QcFieldDef('location', 'Location'),
      QcFieldDef('condition', 'Condition'),
      QcFieldDef('catch_or_bait', 'Bait / Catch Count'),
      QcFieldDef('action_code', 'R / C / L / F / P'),
      QcFieldDef('corrective_action', 'Corrective Action'),
    ],
    initialRows: const [
      {'station_no': 'RB1', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RB2', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RB3', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RB4', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RB5', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RB6', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RG1 (Glue)', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RG2 (Glue)', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'RG3 (Glue)', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC1', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC2', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC3', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC4', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC5', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC6', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC7', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC8', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC9', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
      {'station_no': 'FC10', 'location': '', 'condition': '', 'catch_or_bait': '', 'action_code': '', 'corrective_action': ''},
    ],
    allowAddRow: true,
  ),

  // 16. Production Damage Record (Production damage Record.xlsx)
  QcDailyFormDef(
    id: 'damage_report',
    docCode: 'QC/PDR/01',
    title: 'Production Damage Record',
    category: 'Logistics & Damage',
    subtitle: 'Daily production damage quantity & root-cause log',
    layout: QcFormLayout.repeatingTable,
    tableColumns: const [
      QcFieldDef('item', 'Item'),
      QcFieldDef('total_production', 'Total Production Taken'),
      QcFieldDef('damage_qty', 'Damage Qty'),
      QcFieldDef('reason', 'Reason For Damage'),
      QcFieldDef('incharge_sign', 'Sign Of Incharge'),
    ],
    initialRows: const [
      {'item': '', 'total_production': '', 'damage_qty': '', 'reason': '', 'incharge_sign': ''},
    ],
    allowAddRow: true,
  ),

  // 17. Cleaning Checklist (from Daily files #17)
  QcDailyFormDef(
    id: 'cleaning_checklist',
    docCode: 'QC/CL/01',
    title: 'Cleaning Checklist',
    category: 'Hygiene & Sanitation',
    subtitle: 'Daily equipment & floor cleaning verification',
    layout: QcFormLayout.checklist,
    headerFields: const [
      QcFieldDef('shift_time', 'Shift / Time'),
    ],
    statusColumns: const [QcFieldDef('status', 'Status')],
    statusOptions: const ['OK', 'NOT OK'],
    rows: const [
      QcRowDef('1', 'Production floors swept, washed & sanitized'),
      QcRowDef('2', 'Processing tables & conveyors cleaned & disinfected'),
      QcRowDef('3', 'Mixers, grinders & cooking vessels washed after use'),
      QcRowDef('4', 'Packing machines & sealing jaws wiped clean'),
      QcRowDef('5', 'Drains, traps & waste bins emptied and sanitized'),
      QcRowDef('6', 'Cold room & chiller doors, gaskets & floors cleaned'),
    ],
  ),

  // 18. Oil Usage Log (from Daily files #18)
  QcDailyFormDef(
    id: 'oil_usage',
    docCode: 'QC/OIL/01',
    title: 'Oil Usage Log',
    category: 'Process & Product',
    subtitle: 'Daily cooking oil issue, TPM/quality & replacement log',
    layout: QcFormLayout.repeatingTable,
    tableColumns: const [
      QcFieldDef('shift_or_line', 'Shift / Line'),
      QcFieldDef('oil_type', 'Oil Type'),
      QcFieldDef('opening_qty', 'Opening / Fresh Qty'),
      QcFieldDef('consumed_qty', 'Consumed Qty'),
      QcFieldDef('tpm_or_quality', 'TPM % / Quality'),
      QcFieldDef('remarks', 'Remarks'),
    ],
    initialRows: const [
      {'shift_or_line': '', 'oil_type': '', 'opening_qty': '', 'consumed_qty': '', 'tpm_or_quality': '', 'remarks': ''},
    ],
    allowAddRow: true,
  ),

  // 19. Vehicle Inspection Checklist (CIN/FMT/036A)
  QcDailyFormDef(
    id: 'vehicle_inspection',
    docCode: 'CIN/FMT/036A',
    title: 'Vehicle Inspection Checklist',
    category: 'Logistics & Damage',
    subtitle: 'Exterior, doors, tires, interior & operational safety check',
    layout: QcFormLayout.keyValue,
    headerFields: const [
      QcFieldDef('vehicle_name', 'Vehicle Name'),
      QcFieldDef('vehicle_number', 'Vehicle Number'),
      QcFieldDef('time_of_check', 'Time of Check'),
    ],
    observationLabel: 'Observation',
    actionLabel: 'Remarks',
    rows: const [
      QcRowDef('ext_damage', 'Check for visible damages (scratch, rust, paint etc)', section: 'EXTERIOR INSPECTION'),
      QcRowDef('ext_windshield', 'Inspect windshield & windows for cracks', section: 'EXTERIOR INSPECTION'),
      QcRowDef('ext_lights', 'Headlight, brake light, indicators are functional or not', section: 'EXTERIOR INSPECTION'),
      QcRowDef('ext_mirrors', 'Inspect mirrors', section: 'EXTERIOR INSPECTION'),
      QcRowDef('ext_plates', 'Check license plates (clean & legible)', section: 'EXTERIOR INSPECTION'),
      QcRowDef('ext_leaks', 'Any signs of oil or fuel leakages', section: 'EXTERIOR INSPECTION'),
      QcRowDef('door_smooth', 'All doors open and close smoothly', section: 'DOORS & WINDOWS'),
      QcRowDef('door_seal', 'Check for door alignment & seal condition', section: 'DOORS & WINDOWS'),
      QcRowDef('door_locks', 'Test door locks', section: 'DOORS & WINDOWS'),
      QcRowDef('door_wipers', 'Test wiper operation', section: 'DOORS & WINDOWS'),
      QcRowDef('tire_pressure', 'Check tire pressure on 4 wheels', section: 'TIRES & WHEELS'),
      QcRowDef('tire_cracks', 'Look for cracks, bulges or other damage', section: 'TIRES & WHEELS'),
      QcRowDef('tire_spare', 'Confirm spare tire is accessible', section: 'TIRES & WHEELS'),
      QcRowDef('tire_lugs', 'Check lug nuts are tight and all are present', section: 'TIRES & WHEELS'),
      QcRowDef('int_seats', 'Seats clean and no wear & tears', section: 'INTERIOR CONDITION'),
      QcRowDef('int_belts', 'Are the seatbelts functional', section: 'INTERIOR CONDITION'),
      QcRowDef('int_dash', 'Dashboards & controls - clean and operational', section: 'INTERIOR CONDITION'),
      QcRowDef('int_horn', 'Test horn, dashboard indicators', section: 'INTERIOR CONDITION'),
      QcRowDef('int_oil', 'Engine oil level & condition', section: 'INTERIOR CONDITION'),
      QcRowDef('op_starts', 'Engine starts smoothly', section: 'OPERATIONAL CHECK'),
      QcRowDef('op_brakes', 'Braking is responsive and even', section: 'OPERATIONAL CHECK'),
      QcRowDef('op_sounds', 'Any unusual sounds or vibration', section: 'OPERATIONAL CHECK'),
      QcRowDef('op_pass_fail', 'Operational check pass/fail', section: 'OPERATIONAL CHECK'),
      QcRowDef('op_cleanliness', 'Overall cleanliness of the vehicle', section: 'OPERATIONAL CHECK'),
    ],
    footerFields: const [
      QcFieldDef('additional_findings', 'Any Additional Findings', multiline: true),
      QcFieldDef('checked_by', 'Checked By'),
      QcFieldDef('verified_by', 'Verified By'),
    ],
  ),

  // 20. Product Temperature Monitoring After Blasting (PRODUCT TEMPERATURE.xlsx)
  QcDailyFormDef(
    id: 'product_temperature',
    docCode: 'QC/PT/01',
    title: 'Product Temperature After Blasting',
    category: 'Process & Product',
    subtitle: 'Initial & final product temperature report',
    layout: QcFormLayout.repeatingTable,
    tableColumns: const [
      QcFieldDef('product_name', 'Product Name'),
      QcFieldDef('initial_temp', 'Initial Temperature'),
      QcFieldDef('final_temp', 'Final Temperature'),
      QcFieldDef('remarks', 'Remarks'),
    ],
    initialRows: const [
      {'product_name': '', 'initial_temp': '', 'final_temp': '', 'remarks': ''},
    ],
    allowAddRow: true,
  ),

  // 21. Vehicle Service Report (CIN/FMT/036-B)
  QcDailyFormDef(
    id: 'vehicle_service_report',
    docCode: 'CIN/FMT/036-B',
    title: 'Vehicle Service Report',
    category: 'Logistics & Damage',
    subtitle: 'Vehicle maintenance, service centre & parts replaced log',
    layout: QcFormLayout.keyValue,
    headerFields: const [
      QcFieldDef('date_time', 'Date & Time'),
    ],
    observationLabel: 'Observation',
    actionLabel: 'Remarks',
    rows: const [
      QcRowDef('make_model', 'Make & Model', section: 'VEHICLE INFORMATION'),
      QcRowDef('license_plate', 'License Plate Number', section: 'VEHICLE INFORMATION'),
      QcRowDef('mileage', 'Mileage at Service', section: 'VEHICLE INFORMATION'),
      QcRowDef('puc_status', 'PUC Certificate Status', section: 'VEHICLE INFORMATION'),
      QcRowDef('service_centre', 'Service Centre Name', section: 'SERVICE CENTRE DETAILS'),
      QcRowDef('centre_address', 'Address & Contact Information', section: 'SERVICE CENTRE DETAILS'),
      QcRowDef('technician', 'Name of Technician', section: 'SERVICE CENTRE DETAILS'),
      QcRowDef('service_date', 'Date of Service', section: 'SERVICE DETAILS'),
      QcRowDef('service_type', 'Type of Service', section: 'SERVICE DETAILS'),
      QcRowDef('service_performed', 'List of Service Performed', section: 'SERVICE DETAILS'),
      QcRowDef('parts_replaced', 'Parts Replaced', section: 'SERVICE DETAILS'),
      QcRowDef('total_cost', 'Total Cost', section: 'SERVICE DETAILS'),
      QcRowDef('additional_notes', 'Additional Notes', section: 'SERVICE DETAILS'),
      QcRowDef('satisfactory', 'Is the Service Satisfactory', section: 'SERVICE DETAILS'),
    ],
  ),

  // 22. Air Sampling Analysis Work Sheet
  QcDailyFormDef(
    id: 'air_sampling_worksheet',
    docCode: 'LAB/AS/01',
    title: 'Air Sampling Analysis Work Sheet',
    category: 'Lab & Microbiology',
    subtitle: 'Settle plate method (Plate Count Agar, 35±2°C, 24–48 hrs)',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('analysis_started', 'Analysis Started'),
      QcFieldDef('analysis_ended', 'Analysis Ended'),
      QcFieldDef('exposure_time', 'Plate Exposure Time', hint: '15 min'),
    ],
    tableColumns: const [
      QcFieldDef('sample_location', 'Sample Location'),
      QcFieldDef('location_code', 'Location Code'),
      QcFieldDef('bacterial_cfu', 'Bacterial Colonies (CFU/15m)'),
      QcFieldDef('fungal_cfu', 'Fungal Colonies (CFU/15m)'),
      QcFieldDef('total_cfu', 'Total Colonies (CFU/15m)'),
      QcFieldDef('result', 'Result'),
    ],
    initialRows: const [
      {'sample_location': '', 'location_code': '', 'bacterial_cfu': '', 'fungal_cfu': '', 'total_cfu': '', 'result': ''},
    ],
    allowAddRow: true,
  ),

  // 23. Salmonella Work Sheet 2026
  QcDailyFormDef(
    id: 'salmonella_worksheet',
    docCode: 'LAB/SAL/2026',
    title: 'Salmonella Work Sheet',
    category: 'Lab & Microbiology',
    subtitle: 'Bacteriological analytical method (35±2°C, 24 hrs)',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('analysis_started', 'Analysis Started'),
      QcFieldDef('analysis_ending', 'Analysis Ending'),
    ],
    tableColumns: const [
      QcFieldDef('sample_batch', 'Sample Name / Batch No.'),
      QcFieldDef('sample_code', 'Sample Code'),
      QcFieldDef('sample_qty', 'Qty of Sample'),
      QcFieldDef('lb', 'Pre-Enrich (LB)'),
      QcFieldDef('rv', 'Selective (RV)'),
      QcFieldDef('ttb', 'Selective (TTB)'),
      QcFieldDef('xld', 'Media (XLD)'),
      QcFieldDef('hea', 'Media (HEA)'),
      QcFieldDef('bsa', 'Media (BSA)'),
      QcFieldDef('tsi', 'Presumptive (TSI)'),
      QcFieldDef('lia', 'Presumptive (LIA)'),
      QcFieldDef('result', 'Result'),
    ],
    initialRows: const [
      {'sample_batch': '', 'sample_code': '', 'sample_qty': '', 'lb': '', 'rv': '', 'ttb': '', 'xld': '', 'hea': '', 'bsa': '', 'tsi': '', 'lia': '', 'result': ''},
    ],
    allowAddRow: true,
  ),

  // 24. Work Sheet for TPC
  QcDailyFormDef(
    id: 'tpc_worksheet',
    docCode: 'LAB/TPC/01',
    title: 'Work Sheet for TPC',
    category: 'Lab & Microbiology',
    subtitle: 'Total Plate Count (PCA, 35±2°C, 24–48 hrs)',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('analysis_started', 'Analysis Started'),
      QcFieldDef('analysis_ended', 'Analysis Ended'),
    ],
    tableColumns: const [
      QcFieldDef('sample_batch', 'Sample Name / Batch No.'),
      QcFieldDef('sample_code', 'Sample Code'),
      QcFieldDef('sample_qty', 'Qty of Sample'),
      QcFieldDef('plated_dilutions', 'Plated Dilutions'),
      QcFieldDef('result', 'Result'),
    ],
    initialRows: const [
      {'sample_batch': '', 'sample_code': '', 'sample_qty': '', 'plated_dilutions': '', 'result': ''},
    ],
    allowAddRow: true,
  ),

  // 25. E.Coli Work Sheet 2026
  QcDailyFormDef(
    id: 'ecoli_worksheet',
    docCode: 'LAB/EC/2026',
    title: 'E.Coli Work Sheet',
    category: 'Lab & Microbiology',
    subtitle: 'VRBA, BGLB, EC Broth, EMB Agar, Gram & IMViC biochemicals',
    layout: QcFormLayout.repeatingTable,
    headerFields: const [
      QcFieldDef('analysis_started', 'Analysis Started'),
      QcFieldDef('analysis_ended', 'Analysis Ended'),
    ],
    tableColumns: const [
      QcFieldDef('sample_batch', 'Sample Name / Batch No.'),
      QcFieldDef('sample_code', 'Sample Code'),
      QcFieldDef('sample_qty', 'Qty of Sample'),
      QcFieldDef('plated_dilutions', 'Plated Dilutions'),
      QcFieldDef('vrba', 'VRBA'),
      QcFieldDef('bglb', 'BGLB'),
      QcFieldDef('ec_broth', 'EC Broth'),
      QcFieldDef('emb_agar', 'EMB Agar'),
      QcFieldDef('gram_staining', 'Gram Staining'),
      QcFieldDef('indole', 'Indole'),
      QcFieldDef('mr', 'MR'),
      QcFieldDef('vp', 'VP'),
      QcFieldDef('citrate', "Kosser's Citrate"),
      QcFieldDef('result', 'Result'),
    ],
    initialRows: const [
      {'sample_batch': '', 'sample_code': '', 'sample_qty': '', 'plated_dilutions': '', 'vrba': '', 'bglb': '', 'ec_broth': '', 'emb_agar': '', 'gram_staining': '', 'indole': '', 'mr': '', 'vp': '', 'citrate': '', 'result': ''},
    ],
    allowAddRow: true,
  ),
];
