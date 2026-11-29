import * as fs from 'node:fs';
import * as path from 'node:path';
import { describe, expect, it } from 'vitest';
import {
  evaluateRevisionCoalescing,
  resolveCardVectorMerge,
  resolveCustomThemeMerge,
  type VectorIncomingCardPatch,
  type VectorServerCard
} from '../src/sync/conflictResolver';
import type { PushResultStatus, RevisionKind } from '../src/types';

interface GoldenVectorFile {
  schemaVersion: number;
  mergeVectors: Array<{
    id: string;
    description: string;
    serverCard: VectorServerCard;
    incoming: VectorIncomingCardPatch;
    expected: {
      status: PushResultStatus;
      serverRev: number;
      winningTitle: string;
      winningBodyText: string;
      winningFrameX: number;
      conflictBackupCreated: boolean;
      conflictBackupBodyText: string | null;
      revived: boolean;
    };
  }>;
  coalescingVectors: Array<{
    id: string;
    lastKind: RevisionKind | null;
    lastDeviceId: string | null;
    lastCreatedAtMs: number | null;
    lastContentHash: string | null;
    newDeviceId: string;
    newTimestampMs: number;
    newContentHash: string;
    requestedKind: RevisionKind;
    expectedAction: 'skip_noop' | 'update_in_place' | 'insert_new';
  }>;
}

const vectorFilePath = path.resolve(
  __dirname,
  '../../shared/sync-contract/conflict-test-vectors.json'
);
const vectors = JSON.parse(fs.readFileSync(vectorFilePath, 'utf8')) as GoldenVectorFile;

describe('shared/sync-contract/conflict-test-vectors.json', () => {
  it('loads schemaVersion 1 golden vectors', () => {
    expect(vectors.schemaVersion).toBe(1);
    expect(vectors.mergeVectors.length).toBeGreaterThanOrEqual(5);
    expect(vectors.coalescingVectors.length).toBeGreaterThanOrEqual(5);
  });

  for (const vector of vectors.mergeVectors) {
    it(`mergeVector: ${vector.id}`, () => {
      const result = resolveCardVectorMerge(vector.serverCard, vector.incoming);
      expect(result.status).toBe(vector.expected.status);
      expect(result.serverRev).toBe(vector.expected.serverRev);
      expect(result.winningTitle).toBe(vector.expected.winningTitle);
      expect(result.winningBodyText).toBe(vector.expected.winningBodyText);
      expect(result.winningFrameX).toBe(vector.expected.winningFrameX);
      expect(result.conflictBackupCreated).toBe(vector.expected.conflictBackupCreated);
      expect(result.conflictBackupBodyText).toBe(vector.expected.conflictBackupBodyText);
      expect(result.revived).toBe(vector.expected.revived);
    });
  }

  for (const vector of vectors.coalescingVectors) {
    it(`coalescingVector: ${vector.id}`, () => {
      const action = evaluateRevisionCoalescing({
        lastKind: vector.lastKind,
        lastDeviceId: vector.lastDeviceId,
        lastCreatedAtMs: vector.lastCreatedAtMs,
        lastContentHash: vector.lastContentHash,
        newDeviceId: vector.newDeviceId,
        newTimestampMs: vector.newTimestampMs,
        newContentHash: vector.newContentHash,
        requestedKind: vector.requestedKind
      });
      expect(action).toBe(vector.expectedAction);
    });
  }

  it('duplicates custom theme cleanly on same-field concurrent conflict', () => {
    const res = resolveCustomThemeMerge({
      serverName: 'Ocean Frost',
      serverPayload: { blurIntensity: 0.7, accentHex: '#2563EB' },
      serverRev: 3,
      serverDeletedAtMs: null,
      serverFieldTimestamps: { name: 1000, blurIntensity: 4000, accentHex: 1000 },
      serverFieldRevs: { name: 1, blurIntensity: 3, accentHex: 1 },
      incomingBaseRev: 2,
      incomingTimestampMs: 5000,
      incomingChangedFields: ['blurIntensity'],
      incomingName: 'Ocean Frost',
      incomingPayload: { blurIntensity: 0.35, accentHex: '#2563EB' },
      actorDeviceName: 'MacBook Air'
    });

    expect(res.status).toBe('conflict_backup_saved');
    expect(res.nextServerRev).toBe(4);
    expect(res.winningPayload.blurIntensity).toBe(0.35);
    expect(res.conflictDuplicate).not.toBeNull();
    expect(res.conflictDuplicate?.name).toBe('Ocean Frost (Conflict — MacBook Air)');
    expect(res.conflictDuplicate?.payload.blurIntensity).toBe(0.7);
  });
});
