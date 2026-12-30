/**
 * GeoJSON payload 契約 2.2.0（E1-4 改訂5：屋内の階・区画・開口・階段の遷移）の JSON Schema。
 *
 * スキーマ単体の検証。階の高さ・区画・遷移の参照整合は NexusStudio の MapDatasetValidator で確かめる
 * （このツールの validate は、まだ改訂5 の参照整合を調べない）。
 */

import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { test } from 'node:test';

import { createSchemaValidator } from '../src/validate.mjs';
import { REPO_EXAMPLE_PATH, REPO_SCHEMA_PATH } from './helpers.mjs';

const validate = createSchemaValidator(REPO_SCHEMA_PATH);
const EXAMPLE_2_2_PATH = path.join(path.dirname(REPO_EXAMPLE_PATH), 'map-dataset-geojson-v2.2.example.json');

/** @returns {any} */
function example() {
  return JSON.parse(readFileSync(EXAMPLE_2_2_PATH, 'utf8'));
}

/**
 * @param {any} dataset
 * @param {string} id
 */
function feature(dataset, id) {
  const found = dataset.features.find((/** @type {any} */ item) => item.id === id);
  assert.ok(found, `例に Feature "${id}" がない`);
  return found;
}

/**
 * @param {string} label
 * @param {(dataset: any) => void} change
 */
function accepts(label, change) {
  test(`v2.2: ${label}を受理する`, () => {
    const dataset = example();
    change(dataset);
    assert.equal(validate(dataset), true, JSON.stringify(validate.errors));
  });
}

/**
 * @param {string} label
 * @param {(dataset: any) => void} breakIt
 */
function rejects(label, breakIt) {
  test(`v2.2: ${label}を拒否する`, () => {
    const dataset = example();
    breakIt(dataset);
    assert.equal(validate(dataset), false);
  });
}

accepts('正常例', () => {});

accepts('新しい種別を使わない 2.2.0', (dataset) => {
  const base = JSON.parse(readFileSync(REPO_EXAMPLE_PATH, 'utf8'));
  dataset.nexus.floors = base.nexus.floors;
  dataset.features = base.features;
});

accepts('room_id のない区画と、区画1件だけの開口', (dataset) => {
  delete feature(dataset, 'mb_2f_sp_003').properties.room_id;
  feature(dataset, 'mb_2f_op_001').properties.area_ids = ['mb_2f_sp_003'];
});

// 2.0.0 と、欠番の 2.1.0。新しい種別と高さは、片方だけでも 2.0.0 では使えない。
rejects('欠番の schema_version 2.1.0', (dataset) => {
  dataset.nexus.schema_version = '2.1.0';
});

for (const type of ['floor_outline', 'indoor_area', 'opening', 'indoor_transition']) {
  rejects(`2.0.0 の payload にある ${type}`, (dataset) => {
    dataset.nexus.schema_version = '2.0.0';
    for (const floor of dataset.nexus.floors) delete floor.relative_height_m;
    dataset.features = dataset.features.filter(
      (/** @type {any} */ item) =>
        item.properties.feature_type === type ||
        !['floor_outline', 'indoor_area', 'opening', 'indoor_transition'].includes(item.properties.feature_type),
    );
  });
}

test('v2.2: 2.0.0 の payload は、高さと新しい種別を除けば受理し、高さだけを足すと拒否する', () => {
  const dataset = JSON.parse(readFileSync(REPO_EXAMPLE_PATH, 'utf8'));
  assert.equal(validate(dataset), true, JSON.stringify(validate.errors));
  dataset.nexus.floors[0].relative_height_m = 0;
  assert.equal(validate(dataset), false);
});

// 必須項目
for (const [id, names] of /** @type {[string, string[]][]} */ ([
  ['mb_2f_ol_001', ['building_id', 'floor_id', 'coverage']],
  ['mb_2f_sp_001', ['building_id', 'floor_id', 'area_kind']],
  ['mb_2f_op_001', ['building_id', 'floor_id', 'opening_kind', 'area_ids']],
  [
    'mb_tr_001',
    [
      'building_id',
      'transition_kind',
      'from_node_id',
      'to_node_id',
      'bidirectional',
      'accessibility',
      'distance_m',
      'estimated_seconds',
      'width_m',
      'segments',
    ],
  ],
])) {
  for (const name of names) {
    rejects(`${name} のない ${id}`, (dataset) => {
      delete feature(dataset, id).properties[name];
    });
  }
}

// 値・字句・geometry の型
for (const [label, id, name, value] of /** @type {[string, string, string, unknown][]} */ ([
  ['一覧にない coverage', 'mb_2f_ol_001', 'coverage', 'half'],
  ['一覧にない area_kind', 'mb_2f_sp_001', 'area_kind', 'hall'],
  ['一覧にない opening_kind', 'mb_2f_op_001', 'opening_kind', 'window'],
  ['stairs 以外の transition_kind', 'mb_tr_001', 'transition_kind', 'elevator'],
  ['not_accessible 以外の階段', 'mb_tr_001', 'accessibility', 'accessible'],
  ['floor_id を持つ遷移', 'mb_tr_001', 'floor_id', 'mb_1f'],
  ['屋外ノードにつながる遷移', 'mb_tr_001', 'from_node_id', 'campus_n_020'],
  ['幅 0 の階段', 'mb_tr_001', 'width_m', 0],
  ['空の segments', 'mb_tr_001', 'segments', []],
  ['負の段数', 'mb_tr_001', 'segments', [{ step_count: -1 }]],
  ['小数の段数', 'mb_tr_001', 'segments', [{ step_count: 1.5 }]],
  ['1段の高さを持つ segments', 'mb_tr_001', 'segments', [{ step_count: 6, step_height_m: 0.16 }]],
  ['空の area_ids', 'mb_2f_op_001', 'area_ids', []],
  ['3件の area_ids', 'mb_2f_op_001', 'area_ids', ['mb_2f_sp_001', 'mb_2f_sp_002', 'mb_2f_sp_003']],
  ['同じ区画を2回書いた area_ids', 'mb_2f_op_001', 'area_ids', ['mb_2f_sp_001', 'mb_2f_sp_001']],
  ['room_id と name の両方を持つ区画', 'mb_2f_sp_003', 'name', '2B教室'],
  ['room_id を持つ廊下', 'mb_2f_sp_001', 'room_id', 'mb_2f_cl_002'],
  ['room_id を持つ非公開の区画', 'mb_2f_sp_004', 'room_id', 'mb_2f_cl_002'],
  ['オブジェクトの name', 'mb_1f_sp_004', 'name', { ja: '自動販売機' }],
])) {
  rejects(label, (dataset) => {
    feature(dataset, id).properties[name] = value;
  });
}

for (const [id, wrong] of [
  ['mb_2f_ol_001', 'mb_ol_001'],
  ['mb_2f_sp_001', 'mb_2f_sp_1'],
  ['mb_2f_op_001', 'mb_2f_op_000'],
  ['mb_tr_001', 'mb_1f_tr_001'],
]) {
  rejects(`形式の違う ID ${wrong}`, (dataset) => {
    feature(dataset, id).id = wrong;
  });
}

for (const [id, other] of [
  ['mb_2f_ol_001', 'mb_2f_op_001'],
  ['mb_2f_sp_001', 'mb_2f_op_001'],
  ['mb_2f_op_001', 'mb_2f_sp_001'],
  ['mb_tr_001', 'mb_2f_sp_001'],
]) {
  rejects(`geometry の型が違う ${id}`, (dataset) => {
    feature(dataset, id).geometry = feature(dataset, other).geometry;
  });
}

rejects('geometry が null の区画', (dataset) => {
  feature(dataset, 'mb_2f_sp_001').geometry = null;
});

rejects('3点の開口', (dataset) => {
  const { coordinates } = feature(dataset, 'mb_2f_op_001').geometry;
  coordinates.push(coordinates[0]);
});

rejects('文字列の relative_height_m', (dataset) => {
  dataset.nexus.floors[0].relative_height_m = '0';
});
