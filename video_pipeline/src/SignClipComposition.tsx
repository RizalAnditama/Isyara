import React from 'react';
import {
  AbsoluteFill,
  OffthreadVideo,
  staticFile,
} from 'remotion';

export interface SignClipProps {
  signSystemId: string;
  conceptId: string;
  glossLabel: string;
  appLocaleLabel: string;
  rawClipPath: string;
  accentColor: string;
}

export const SignClipComposition: React.FC<SignClipProps> = ({
  signSystemId,
  glossLabel,
  appLocaleLabel,
  rawClipPath,
  accentColor,
}) => {
  return (
    <AbsoluteFill
      style={{
        backgroundColor: '#131F24',
        fontFamily: 'Nunito, sans-serif',
        justifyContent: 'space-between',
      }}
    >
      <AbsoluteFill>
        {rawClipPath ? (
          <OffthreadVideo
            src={staticFile(rawClipPath)}
            style={{ width: '100%', height: '100%', objectFit: 'cover' }}
          />
        ) : null}
      </AbsoluteFill>

      <div
        style={{
          position: 'relative',
          display: 'flex',
          justifyContent: 'space-between',
          alignItems: 'center',
          padding: 16,
        }}
      >
        <span
          style={{
            backgroundColor: accentColor || '#0077B6',
            color: '#FFFFFF',
            fontWeight: 800,
            fontSize: 16,
            padding: '6px 12px',
            borderRadius: 10,
            letterSpacing: 0.6,
          }}
        >
          {signSystemId.toUpperCase()}
        </span>
      </div>

      <div
        style={{
          position: 'relative',
          backgroundColor: 'rgba(11, 15, 20, 0.88)',
          padding: '12px 16px',
          borderTop: `3px solid ${accentColor || '#0077B6'}`,
        }}
      >
        <div
          style={{
            color: '#FFFFFF',
            fontSize: 22,
            fontWeight: 800,
            letterSpacing: 0.4,
          }}
        >
          {glossLabel}
        </div>
        <div
          style={{
            color: '#E5E5E5',
            fontSize: 14,
            fontWeight: 700,
            marginTop: 2,
          }}
        >
          {appLocaleLabel}
        </div>
      </div>
    </AbsoluteFill>
  );
};
