import 'package:flutter/material.dart';

import 'feature_chip.dart';

/// Normalized row for [ResultsTable]. The three call sites (round results,
/// top performers, full performance table) feed differently shaped JSON;
/// each page is responsible for projecting its rows into this shape.
class ResultRow {
  const ResultRow({
    required this.id,
    this.val,
    this.cl2,
    this.bdb,
    this.egfr,
    this.mpro,
    this.featureIds = const [],
    this.architecture = '—',
  });
  final String id;
  final num? val;
  final num? cl2;
  final num? bdb;
  final num? egfr;
  final num? mpro;
  final List<String> featureIds;
  final String architecture;
}

/// Shared results table. Layout matches the round-page Results tab:
/// ID · CL1val · CL2 · BDB · EGFR · MPro · features · architecture.
/// CL1val is the model-selection split (LP-PDBBind protocol); CL2/BDB/
/// EGFR/MPro are held-out generalization columns.
class ResultsTable extends StatelessWidget {
  const ResultsTable({
    super.key,
    required this.rows,
    this.idLabel = 'id',
    this.featureMaxWidth = 420,
    this.emptyMessage = 'No rows.',
  });

  final List<ResultRow> rows;
  final String idLabel;
  // Width cap on the features column. Chips inside Wrap to additional
  // lines when they exceed this; the DataTable row grows taller to fit
  // them (see ``dataRowMaxHeight`` below).
  final double featureMaxWidth;
  final String emptyMessage;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return Center(child: Text(emptyMessage));
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SingleChildScrollView(
        child: DataTable(
          columnSpacing: 16,
          // Default ``dataRowMaxHeight`` clips wrapped feature chips so
          // they overlap with the next row. Lift the cap so a cell with
          // many features grows the whole row's height to fit.
          dataRowMinHeight: kMinInteractiveDimension,
          dataRowMaxHeight: double.infinity,
          columns: [
            DataColumn(label: Text(idLabel)),
            const DataColumn(label: Text('CL1 val r')),
            const DataColumn(label: Text('CL2 r')),
            const DataColumn(label: Text('BDB r')),
            const DataColumn(label: Text('EGFR r')),
            const DataColumn(label: Text('MPro r')),
            const DataColumn(label: Text('features')),
            const DataColumn(label: Text('architecture')),
          ],
          rows: [
            for (final r in rows)
              DataRow(cells: [
                DataCell(SelectableText(r.id)),
                DataCell(_metric(r.val)),
                DataCell(_metric(r.cl2)),
                DataCell(_metric(r.bdb)),
                DataCell(_metric(r.egfr)),
                DataCell(_metric(r.mpro)),
                DataCell(Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: FeatureChipList(
                    featureIds: r.featureIds,
                    maxWidth: featureMaxWidth,
                  ),
                )),
                DataCell(Text(r.architecture)),
              ]),
          ],
        ),
      ),
    );
  }

  Widget _metric(num? v) {
    if (v == null) return const Text('—');
    return Text(v.toStringAsFixed(4));
  }
}
