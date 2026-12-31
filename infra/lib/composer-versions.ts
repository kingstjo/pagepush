import * as fs from 'fs';
import * as path from 'path';

/**
 * Reads pinned dependency versions from the Composer Makefile.
 * Single source of truth — versions update automatically when
 * the .Composer submodule is updated.
 */
function readComposerVersions(): { pandoc: string; yq: string } {
  const makefilePath = path.resolve(__dirname, '../../.Composer/Makefile');
  const content = fs.readFileSync(makefilePath, 'utf-8');

  const pandocMatch = content.match(/^override\s+PANDOC_VER\s+:=\s+(.+)$/m);
  const yqMatch = content.match(/^override\s+YQ_VER\s+:=\s+(.+)$/m);

  if (!pandocMatch || !yqMatch) {
    throw new Error(
      'Could not read PANDOC_VER or YQ_VER from .Composer/Makefile. ' +
      'Ensure the Composer submodule is initialized: git submodule update --init'
    );
  }

  return {
    pandoc: pandocMatch[1].trim(),
    yq: yqMatch[1].trim(),
  };
}

export const COMPOSER_VERSIONS = readComposerVersions();
