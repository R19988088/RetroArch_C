#version 450

layout(push_constant) uniform Push
{
   vec4 SourceSize;
   vec4 OriginalSize;
   vec4 OutputSize;
   uint FrameCount;
   uint TotalSubFrames;
   uint CurrentSubFrame;
} params;

layout(std140, set = 0, binding = 0) uniform UBO
{
   mat4 MVP;
   float FI_Enable;
   float FI_Strength;
   float FI_SearchRadius;
   float FI_ArtifactGuard;
} global;

#pragma parameter FI_Enable "GPU Frame Interpolation" 1.0 0.0 1.0 1.0
#pragma parameter FI_Strength "Motion Compensation Strength" 1.0 0.0 1.0 0.05
#pragma parameter FI_SearchRadius "Motion Search Radius" 8.0 4.0 12.0 2.0
#pragma parameter FI_ArtifactGuard "Artifact Guard" 0.7 0.0 1.0 0.05

#pragma stage vertex
layout(location = 0) in vec4 Position;
layout(location = 1) in vec2 TexCoord;
layout(location = 0) out vec2 vTexCoord;

void main()
{
   gl_Position = global.MVP * Position;
   vTexCoord = TexCoord;
}

#pragma stage fragment
layout(location = 0) in vec2 vTexCoord;
layout(location = 0) out vec4 FragColor;

layout(set = 0, binding = 2) uniform sampler2D Source;
layout(set = 0, binding = 3) uniform sampler2D OriginalHistory1;

const vec3 LUMA = vec3(0.299, 0.587, 0.114);

float lumaAt(sampler2D image, vec2 uv)
{
   return dot(texture(image, clamp(uv, vec2(0.0), vec2(1.0))).rgb, LUMA);
}

float motionError(vec2 uv, vec2 motion, vec2 pixelSize)
{
   float error = 0.0;
   error += abs(lumaAt(Source, uv) - lumaAt(OriginalHistory1, uv - motion)) * 2.0;
   error += abs(lumaAt(Source, uv + vec2(pixelSize.x, 0.0)) - lumaAt(OriginalHistory1, uv + vec2(pixelSize.x, 0.0) - motion));
   error += abs(lumaAt(Source, uv - vec2(pixelSize.x, 0.0)) - lumaAt(OriginalHistory1, uv - vec2(pixelSize.x, 0.0) - motion));
   error += abs(lumaAt(Source, uv + vec2(0.0, pixelSize.y)) - lumaAt(OriginalHistory1, uv + vec2(0.0, pixelSize.y) - motion));
   error += abs(lumaAt(Source, uv - vec2(0.0, pixelSize.y)) - lumaAt(OriginalHistory1, uv - vec2(0.0, pixelSize.y) - motion));
   return error / 6.0;
}

vec2 findMotion(vec2 uv, vec2 pixelSize, out float bestError, out float zeroError)
{
   vec2 bestMotion = vec2(0.0);
   zeroError = motionError(uv, vec2(0.0), pixelSize);
   bestError = zeroError;
   float radius = global.FI_SearchRadius;
   float coarseStep = max(2.0, radius * 0.5);

   for (int y = -2; y <= 2; y++)
   {
      for (int x = -2; x <= 2; x++)
      {
         vec2 candidate = clamp(vec2(float(x), float(y)) * coarseStep,
               vec2(-radius), vec2(radius)) * pixelSize;
         float candidateError = motionError(uv, candidate, pixelSize);
         if (candidateError < bestError)
         {
            bestError = candidateError;
            bestMotion = candidate;
         }
      }
   }

   vec2 coarseMotion = bestMotion;
   for (int y = -1; y <= 1; y++)
   {
      for (int x = -1; x <= 1; x++)
      {
         vec2 candidate = coarseMotion + vec2(float(x), float(y)) * pixelSize;
         float candidateError = motionError(uv, candidate, pixelSize);
         if (candidateError < bestError)
         {
            bestError = candidateError;
            bestMotion = candidate;
         }
      }
   }

   return bestMotion;
}

vec3 neighborhoodMinimum(vec2 uv, vec2 pixelSize)
{
   vec3 minimumColor = min(texture(Source, uv).rgb, texture(OriginalHistory1, uv).rgb);
   minimumColor = min(minimumColor, texture(Source, uv + vec2(pixelSize.x, 0.0)).rgb);
   minimumColor = min(minimumColor, texture(Source, uv - vec2(pixelSize.x, 0.0)).rgb);
   minimumColor = min(minimumColor, texture(Source, uv + vec2(0.0, pixelSize.y)).rgb);
   return min(minimumColor, texture(Source, uv - vec2(0.0, pixelSize.y)).rgb);
}

vec3 neighborhoodMaximum(vec2 uv, vec2 pixelSize)
{
   vec3 maximumColor = max(texture(Source, uv).rgb, texture(OriginalHistory1, uv).rgb);
   maximumColor = max(maximumColor, texture(Source, uv + vec2(pixelSize.x, 0.0)).rgb);
   maximumColor = max(maximumColor, texture(Source, uv - vec2(pixelSize.x, 0.0)).rgb);
   maximumColor = max(maximumColor, texture(Source, uv + vec2(0.0, pixelSize.y)).rgb);
   return max(maximumColor, texture(Source, uv - vec2(0.0, pixelSize.y)).rgb);
}

void main()
{
   vec4 currentColor = texture(Source, vTexCoord);
   if (global.FI_Enable < 0.5 || params.TotalSubFrames < 2u ||
       params.CurrentSubFrame >= params.TotalSubFrames || params.FrameCount < 2u)
   {
      FragColor = currentColor;
      return;
   }

   vec2 pixelSize = params.SourceSize.zw;
   float bestError;
   float zeroError;
   vec2 motion = findMotion(vTexCoord, pixelSize, bestError, zeroError);
   float phase = float(params.CurrentSubFrame) / float(params.TotalSubFrames);

   if (zeroError > 0.22)
   {
      FragColor = currentColor;
      return;
   }

   float improvement = (zeroError - bestError) / max(zeroError, 0.0001);
   float confidence = smoothstep(0.04, 0.32, improvement) *
         (1.0 - smoothstep(0.035, 0.14, bestError));
   confidence *= global.FI_Strength;

   vec4 previousWarped = texture(OriginalHistory1,
         clamp(vTexCoord - motion * phase, vec2(0.0), vec2(1.0)));
   vec4 currentWarped = texture(Source,
         clamp(vTexCoord + motion * (1.0 - phase), vec2(0.0), vec2(1.0)));
   vec4 interpolated = mix(previousWarped, currentWarped, phase);

   vec3 minimumColor = neighborhoodMinimum(vTexCoord, pixelSize);
   vec3 maximumColor = neighborhoodMaximum(vTexCoord, pixelSize);
   vec3 guardedColor = clamp(interpolated.rgb,
         minimumColor - vec3(0.03), maximumColor + vec3(0.03));
   interpolated.rgb = mix(interpolated.rgb, guardedColor, global.FI_ArtifactGuard);

   FragColor = mix(currentColor, interpolated, confidence);
}
