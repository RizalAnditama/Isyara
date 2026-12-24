import React from 'react';
import { Composition, registerRoot } from 'remotion';
import { SignClipComposition, SignClipProps } from './SignClipComposition';

const defaultProps: SignClipProps = {
  signSystemId: 'bisindo',
  conceptId: 'halo',
  glossLabel: 'HALO',
  appLocaleLabel: 'Halo',
  rawClipPath: '',
  accentColor: '#0077B6',
};

export const RemotionRoot: React.FC = () => {
  return (
    <Composition
      id="SignClipComposition"
      component={SignClipComposition}
      durationInFrames={90}
      fps={30}
      width={480}
      height={480}
      defaultProps={defaultProps}
    />
  );
};

registerRoot(RemotionRoot);
