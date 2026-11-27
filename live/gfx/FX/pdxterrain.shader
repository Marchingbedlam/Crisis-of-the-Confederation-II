Includes = {
	"cw/pdxterrain.fxh"
	"cw/shadow.fxh"
	"cw/camera.fxh"
	"cw/lighting_util.fxh"
	"cw/lighting.fxh"
	"jomini/jomini_fog.fxh"
	"jomini/map_lighting.fxh"
	"jomini/jomini_fog_of_war.fxh"
	"jomini/jomini_water.fxh"
	"standardfuncsgfx.fxh"
	"bordercolor.fxh"
	"lowspec.fxh"
	"legend.fxh"
	"dynamic_masks.fxh"
	"disease.fxh"
	"shadow_tint.fxh"
	"clouds.fxh"
	"province_effects.fxh"
	"paper_transition.fxh"
	"utility_game.fxh"
	"flatmap.fxh"
}

VertexStruct VS_OUTPUT_PDX_TERRAIN
{
	float4 Position			: PDX_POSITION;
	float3 WorldSpacePos	: TEXCOORD1;
	float4 ShadowProj		: TEXCOORD2;
};

VertexStruct VS_OUTPUT_PDX_TERRAIN_LOW_SPEC
{
	float4 Position			: PDX_POSITION;
	float3 WorldSpacePos	: TEXCOORD1;
	float4 ShadowProj		: TEXCOORD2;
	float3 DetailDiffuse	: TEXCOORD3;
	float4 DetailMaterial	: TEXCOORD4;
	float3 ColorMap			: TEXCOORD5;
	float3 FlatMap			: TEXCOORD6;
	float3 Normal			: TEXCOORD7;
};

VertexShader =
{
	TextureSampler DetailTextures
	{
		Ref = PdxTerrainTextures0
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
		type = "2darray"
	}
	TextureSampler NormalTextures
	{
		Ref = PdxTerrainTextures1
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
		type = "2darray"
	}
	TextureSampler MaterialTextures
	{
		Ref = PdxTerrainTextures2
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
		type = "2darray"
	}
	TextureSampler DetailIndexTexture
	{
		Ref = PdxTerrainTextures3
		MagFilter = "Point"
		MinFilter = "Point"
		MipFilter = "Point"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
	}
	TextureSampler DetailMaskTexture
	{
		Ref = PdxTerrainTextures4
		MagFilter = "Point"
		MinFilter = "Point"
		MipFilter = "Point"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
	}
	TextureSampler ColorTexture
	{
		Ref = PdxTerrainColorMap
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
	}
	TextureSampler FlatMapTexture
	{
		Ref = TerrainFlatMap
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
	}

	Code
	[[
		VS_OUTPUT_PDX_TERRAIN TerrainVertex( float2 WithinNodePos, float2 NodeOffset, float NodeScale, float2 LodDirection, float LodLerpFactor )
		{
			STerrainVertex Vertex = CalcTerrainVertex( WithinNodePos, NodeOffset, NodeScale, LodDirection, LodLerpFactor );

			#ifdef TERRAIN_FLAT_MAP_LERP
				Vertex.WorldSpacePos.y = lerp( Vertex.WorldSpacePos.y, FlatMapHeight, FlatMapLerp );
			#endif
			#ifdef TERRAIN_FLAT_MAP
				Vertex.WorldSpacePos.y = FlatMapHeight;
			#endif

			VS_OUTPUT_PDX_TERRAIN Out;
			Out.WorldSpacePos = Vertex.WorldSpacePos;

			Out.Position = FixProjectionAndMul( ViewProjectionMatrix, float4( Vertex.WorldSpacePos, 1.0 ) );
			Out.ShadowProj = mul( ShadowMapTextureMatrix, float4( Vertex.WorldSpacePos, 1.0 ) );

			return Out;
		}

		// Copies of the pixels shader CalcHeightBlendFactors and CalcDetailUV functions
		float4 CalcHeightBlendFactors( float4 MaterialHeights, float4 MaterialFactors, float BlendRange )
		{
			float4 Mat = MaterialHeights + MaterialFactors;
			float BlendStart = max( max( Mat.x, Mat.y ), max( Mat.z, Mat.w ) ) - BlendRange;

			float4 MatBlend = max( Mat - vec4( BlendStart ), vec4( 0.0 ) );

			float Epsilon = 0.00001;
			return float4( MatBlend ) / ( dot( MatBlend, vec4( 1.0 ) ) + Epsilon );
		}

		float2 CalcDetailUV( float2 WorldSpacePosXZ )
		{
			return (WorldSpacePosXZ + DetailTileOffset) * DetailTileFactor;
		}

		// A low spec vertex buffer version of CalculateDetails
		void CalculateDetailsLowSpec( float2 WorldSpacePosXZ, out float3 DetailDiffuse, out float4 DetailMaterial )
		{
			float2 DetailCoordinates = WorldSpacePosXZ * WorldSpaceToDetail;
			float2 DetailCoordinatesScaled = DetailCoordinates * DetailTextureSize;
			float2 DetailCoordinatesScaledFloored = floor( DetailCoordinatesScaled );
			float2 DetailCoordinatesFrac = DetailCoordinatesScaled - DetailCoordinatesScaledFloored;
			DetailCoordinates = DetailCoordinatesScaledFloored * DetailTexelSize + DetailTexelSize * 0.5;

			float4 Factors = float4(
				(1.0 - DetailCoordinatesFrac.x) * (1.0 - DetailCoordinatesFrac.y),
				DetailCoordinatesFrac.x * (1.0 - DetailCoordinatesFrac.y),
				(1.0 - DetailCoordinatesFrac.x) * DetailCoordinatesFrac.y,
				DetailCoordinatesFrac.x * DetailCoordinatesFrac.y
			);

			float4 DetailIndex = PdxTex2DLod0( DetailIndexTexture, DetailCoordinates ) * 255.0;
			float4 DetailMask = PdxTex2DLod0( DetailMaskTexture, DetailCoordinates ) * Factors[0];

			float2 Offsets[3];
			Offsets[0] = float2( DetailTexelSize.x, 0.0 );
			Offsets[1] = float2( 0.0, DetailTexelSize.y );
			Offsets[2] = float2( DetailTexelSize.x, DetailTexelSize.y );

			for ( int k = 0; k < 3; ++k )
			{
				float2 DetailCoordinates2 = DetailCoordinates + Offsets[k];

				float4 DetailIndices = PdxTex2DLod0( DetailIndexTexture, DetailCoordinates2 ) * 255.0;
				float4 DetailMasks = PdxTex2DLod0( DetailMaskTexture, DetailCoordinates2 ) * Factors[k+1];

				for ( int i = 0; i < 4; ++i )
				{
					for ( int j = 0; j < 4; ++j )
					{
						if ( DetailIndex[j] == DetailIndices[i] )
						{
							DetailMask[j] += DetailMasks[i];
						}
					}
				}
			}

			// We don't use different detail UVs per material like in the normal pdxterrain shader
			float2 DetailUV = CalcDetailUV( WorldSpacePosXZ );

			float4 DiffuseTexture0 = PdxTex2DLod0( DetailTextures, float3( DetailUV, DetailIndex[0] ) ) * smoothstep( 0.0, 0.1, DetailMask[0] );
			float4 DiffuseTexture1 = PdxTex2DLod0( DetailTextures, float3( DetailUV, DetailIndex[1] ) ) * smoothstep( 0.0, 0.1, DetailMask[1] );
			float4 DiffuseTexture2 = PdxTex2DLod0( DetailTextures, float3( DetailUV, DetailIndex[2] ) ) * smoothstep( 0.0, 0.1, DetailMask[2] );
			float4 DiffuseTexture3 = PdxTex2DLod0( DetailTextures, float3( DetailUV, DetailIndex[3] ) ) * smoothstep( 0.0, 0.1, DetailMask[3] );

			float4 BlendFactors = CalcHeightBlendFactors( float4( DiffuseTexture0.a, DiffuseTexture1.a, DiffuseTexture2.a, DiffuseTexture3.a ), DetailMask, DetailBlendRange );

			DetailDiffuse = DiffuseTexture0.rgb * BlendFactors[0] +
							DiffuseTexture1.rgb * BlendFactors[1] +
							DiffuseTexture2.rgb * BlendFactors[2] +
							DiffuseTexture3.rgb * BlendFactors[3];

			DetailMaterial = vec4( 0.0 );

			for ( int i = 0; i < 4; ++i )
			{
				float BlendFactor = BlendFactors[i];
				if ( BlendFactor > 0.0 )
				{
					float3 ArrayUV = float3( DetailUV, DetailIndex[i] );
					float4 NormalTexture = PdxTex2DLod0( NormalTextures, ArrayUV );
					float4 MaterialTexture = PdxTex2DLod0( MaterialTextures, ArrayUV );

					DetailMaterial += MaterialTexture * BlendFactor;
				}
			}
		}

		VS_OUTPUT_PDX_TERRAIN_LOW_SPEC TerrainVertexLowSpec( float2 WithinNodePos, float2 NodeOffset, float NodeScale, float2 LodDirection, float LodLerpFactor )
		{
			STerrainVertex Vertex = CalcTerrainVertex( WithinNodePos, NodeOffset, NodeScale, LodDirection, LodLerpFactor );

			#ifdef TERRAIN_FLAT_MAP_LERP
				Vertex.WorldSpacePos.y = lerp( Vertex.WorldSpacePos.y, FlatMapHeight, FlatMapLerp );
			#endif
			#ifdef TERRAIN_FLAT_MAP
				Vertex.WorldSpacePos.y = FlatMapHeight;
			#endif

			VS_OUTPUT_PDX_TERRAIN_LOW_SPEC Out;
			Out.WorldSpacePos = Vertex.WorldSpacePos;

			Out.Position = FixProjectionAndMul( ViewProjectionMatrix, float4( Vertex.WorldSpacePos, 1.0 ) );
			Out.ShadowProj = mul( ShadowMapTextureMatrix, float4( Vertex.WorldSpacePos, 1.0 ) );

			CalculateDetailsLowSpec( Vertex.WorldSpacePos.xz, Out.DetailDiffuse, Out.DetailMaterial );

			float2 ColorMapCoords = Vertex.WorldSpacePos.xz * WorldSpaceToTerrain0To1;

#if defined( PDX_OSX ) && defined( PDX_OPENGL )
			// We're limited to the amount of samplers we can bind at any given time on Mac, so instead
			// we disable the usage of ColorTexture (since its effects are very subtle) and assign a
			// default value here instead.
			Out.ColorMap = float3( vec3( 0.5 ) );
#else
			Out.ColorMap = ToLinear( PdxTex2DLod0( ColorTexture, float2( ColorMapCoords.x, 1.0 - ColorMapCoords.y ) ).rgb );
#endif

			Out.FlatMap = float3( vec3( 0.5f ) ); // neutral overlay
			#ifdef TERRAIN_FLAT_MAP_LERP
				Out.FlatMap = lerp( Out.FlatMap, PdxTex2DLod0( FlatMapTexture, float2( ColorMapCoords.x, 1.0 - ColorMapCoords.y ) ).rgb, FlatMapLerp );
			#endif

			Out.Normal = CalculateNormal( Vertex.WorldSpacePos.xz );

			return Out;
		}
	]]

	MainCode VertexShader
	{
		Input = "VS_INPUT_PDX_TERRAIN"
		Output = "VS_OUTPUT_PDX_TERRAIN"
		Code
		[[
			PDX_MAIN
			{
				return TerrainVertex( Input.UV, Input.NodeOffset_Scale_Lerp.xy, Input.NodeOffset_Scale_Lerp.z, Input.LodDirection, Input.NodeOffset_Scale_Lerp.w );
			}
		]]
	}

	MainCode VertexShaderSkirt
	{
		Input = "VS_INPUT_PDX_TERRAIN_SKIRT"
		Output = "VS_OUTPUT_PDX_TERRAIN"
		Code
		[[
			PDX_MAIN
			{
				VS_OUTPUT_PDX_TERRAIN Out = TerrainVertex( Input.UV, Input.NodeOffset_Scale_Lerp.xy, Input.NodeOffset_Scale_Lerp.z, Input.LodDirection, Input.NodeOffset_Scale_Lerp.w );

				float3 Position = FixPositionForSkirt( Out.WorldSpacePos, Input.VertexID );
				Out.Position = FixProjectionAndMul( ViewProjectionMatrix, float4( Position, 1.0 ) );

				return Out;
			}
		]]
	}

	MainCode VertexShaderLowSpec
	{
		Input = "VS_INPUT_PDX_TERRAIN"
		Output = "VS_OUTPUT_PDX_TERRAIN_LOW_SPEC"
		Code
		[[
			PDX_MAIN
			{
				return TerrainVertexLowSpec( Input.UV, Input.NodeOffset_Scale_Lerp.xy, Input.NodeOffset_Scale_Lerp.z, Input.LodDirection, Input.NodeOffset_Scale_Lerp.w );
			}
		]]
	}

	MainCode VertexShaderLowSpecSkirt
	{
		Input = "VS_INPUT_PDX_TERRAIN_SKIRT"
		Output = "VS_OUTPUT_PDX_TERRAIN_LOW_SPEC"
		Code
		[[
			PDX_MAIN
			{
				VS_OUTPUT_PDX_TERRAIN_LOW_SPEC Out = TerrainVertexLowSpec( Input.UV, Input.NodeOffset_Scale_Lerp.xy, Input.NodeOffset_Scale_Lerp.z, Input.LodDirection, Input.NodeOffset_Scale_Lerp.w );

				float3 Position = FixPositionForSkirt( Out.WorldSpacePos, Input.VertexID );
				Out.Position = FixProjectionAndMul( ViewProjectionMatrix, float4( Position, 1.0 ) );

				return Out;
			}
		]]
	}
}


PixelShader =
{
	# PdxTerrain uses texture index 0 - 6

	# Jomini specific
	TextureSampler ShadowMap
	{
		Ref = PdxShadowmap
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
		CompareFunction = less_equal
		SamplerType = "Compare"
	}

	# Game specific
	TextureSampler FogOfWarAlpha
	{
		Ref = JominiFogOfWar
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
	}
	TextureSampler FlatMapTexture
	{
		Ref = TerrainFlatMap
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
	}
	TextureSampler EnvironmentMap
	{
		Ref = JominiEnvironmentMap
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Clamp"
		SampleModeV = "Clamp"
		Type = "Cube"
	}
	TextureSampler WaterColorTexture
	{
		Ref = JominiWaterTexture0
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Wrap"
		SampleModeV = "Wrap"
	}
	TextureSampler SurroundFlatMapMask
	{
		Ref = SurroundFlatMapMask
		MagFilter = "Linear"
		MinFilter = "Linear"
		MipFilter = "Linear"
		SampleModeU = "Border"
		SampleModeV = "Border"
		Border_Color = { 1 1 1 1 }
		File = "gfx/map/surround_map/surround_mask.dds"
	}

	Code
	[[
		static const float UNDERWATER_CLIP_OFFSET = 0.00001f;
		static const float TERRAIN_SKIRT_CLIP_OFFSET = 0.01f;
		void CheckClipNeeded( float TerrainHeight, float2 MapCoords, float StartColorOverlayHeightBlend )
		{
			#ifdef TERRAIN_SKIRT
				clip( TerrainHeight - TERRAIN_SKIRT_CLIP_OFFSET );
			#endif

			#ifdef UNDERWATER
				// When doing the refraction pass and applying the Color Overlay, skip the parts above the ocean.
				if ( StartColorOverlayHeightBlend > 0.99f )
				{
					clip( _RefractionCullHeight - TerrainHeight );
				}
			#endif
			clip( vec2( 1.0f ) - MapCoords );
		}
	]]

	MainCode PixelShader
	{
		Input = "VS_OUTPUT_PDX_TERRAIN"
		Output = "PDX_COLOR"
		Code
		[[

			PDX_MAIN
			{
				// MOD(COTC)
				return float4( 0, 0, 0, 0 );
				// END MOD
				float FullColorOverlayFactor = 0.0f;
				bool IsFullyColorOverlay = false;

				const float2 ColorMapCoords = Input.WorldSpacePos.xz * WorldSpaceToTerrain0To1;
				CheckClipNeeded( Input.WorldSpacePos.y, ColorMapCoords, _StartColorOverlayHeightBlend * _EnabledTerrainCulling );
				const float2 ColorMapCoordsInvertY = float2( ColorMapCoords.x, 1.0f - ColorMapCoords.y );
			#ifndef UNDERWATER
				// Skip terrain rendering below the ocean surface.
				if ( Input.WorldSpacePos.y < UNDERWATER_CLIP_OFFSET && _EnabledTerrainCulling > 0.99f)
				{
					return float4( _UnderwaterTerrainColor.rgb, 0.0f );
				}
				EffectIntensities ConditionData;
				BilinearSampleProvinceEffectsMask( ColorMapCoords, ConditionData );
			#endif

				float3 FlatMap = float3( 0.5f, 0.5f, 0.5f ); // neutral overlay
				#ifdef TERRAIN_FLAT_MAP_LERP
					float FlatMapAlpha = 1.0f;
					if ( FlatMapLerp > 0.0f )
					{
						float4 FlatMapSample = PdxTex2D( FlatMapTexture, ColorMapCoordsInvertY );
						FlatMap = lerp( FlatMap, FlatMapSample.rgb, FlatMapLerp );
						FlatMapAlpha = FlatMapSample.a;
					}
				#endif

				#ifdef TERRAIN_COLOR_OVERLAY
					float3 BorderColor;
					float BorderPreLightingBlend;
					float BorderPostLightingBlend;
					GetBorderColorAndBlendGame( Input.WorldSpacePos.xz, FlatMap, BorderColor, BorderPreLightingBlend, BorderPostLightingBlend, ConditionData._DivergentRites );

					FullColorOverlayFactor = BorderPreLightingBlend + BorderPostLightingBlend;
					FullColorOverlayFactor *= _FullyColorOverlayHeightBlend * _EnabledTerrainCulling;
				#endif
				if ( FullColorOverlayFactor > 0.99f )
				{
					IsFullyColorOverlay = true;
				}

				float4 DetailDiffuse = vec4( 0.0f );
				float3 DetailNormal = float3( 0.0f, 1.0f, 0.0f );
				float4 DetailMaterial = vec4( 0.0f );
				float ShadowTerm = 1.0f;
				if( !IsFullyColorOverlay )
				{
					CalculateDetails( Input.WorldSpacePos.xz, DetailDiffuse, DetailNormal, DetailMaterial );
					ShadowTerm = CalculateShadow( Input.ShadowProj, ShadowMap );
				}

				float FogOfWarAlphaValue = PdxTex2D( FogOfWarAlpha, ColorMapCoords).r;
#if defined( PDX_OSX ) && defined( PDX_OPENGL )
				// We're limited to the amount of samplers we can bind at any given time on Mac, so instead
				// we disable the usage of ColorTexture (since its effects are very subtle) and assign a
				// default value here instead.
				float3 ColorMap = float3( vec3( 0.5f ) );
				float ColorDarken = 1.0f;
#else
				float4 ColorMapSample = ToLinear( PdxTex2D( ColorTexture, ColorMapCoordsInvertY ) );
				float ColorDarken = ColorMapSample.a;
				float3 ColorMap = ColorMapSample.rgb;
#endif
				float SnowHighlight = 0.0f;
				float3 Normal = CalculateNormal( Input.WorldSpacePos.xz );
				float WaterMask = 0.0f;
				#ifndef UNDERWATER
					float3 ReorientedNormal = Normal;
					float3 ShadingNormal = Normal;
					if( !IsFullyColorOverlay )
					{
						float WaterNormalLerp = 0.0f;
						ApplyProvinceEffectsTerrain( ConditionData, DetailDiffuse, DetailNormal, DetailMaterial, Normal, Input.WorldSpacePos, ColorMapCoords, WaterNormalLerp );

						// Use the property that only water has lower roughness to determine the mask
						WaterMask = smoothstep( 0.64f, 1.0f, 1 - DetailMaterial.a ) * ( 1.0f - ConditionData._Drought );

#if !( defined( PDX_OSX ) && defined( PDX_OPENGL ) )
						
						if ( WaterMask > 0.0001f )
						{
							float4 WaterColor = PdxTex2D( WaterColorTexture, ColorMapCoordsInvertY );
							float WaterLuma = max( dot( WaterColor.rgb, float3( 0.2126f, 0.7152f, 0.0722f ) ), 0.001f );
							DetailDiffuse.rgb = lerp( DetailDiffuse.rgb, WaterColor.rgb * ( DetailDiffuse.rgb * ( 0.5f / WaterLuma ) + 0.5f ), WaterMask * WaterColor.a );
						}
#endif
						WaterNormalLerp = max( WaterNormalLerp, WaterMask);
						ReorientedNormal = ReorientNormal(
							lerp( Normal, float3( 0.0f, 1.0f, 0.0f ), WaterNormalLerp ),
							DetailNormal );
						// "wet" materials and flood still get terrain shading
						ShadingNormal = ReorientNormal( Normal, DetailNormal );
						ApplySnowMaterialTerrain( DetailDiffuse, DetailNormal, DetailMaterial, Normal, Input.WorldSpacePos.xz, ColorMapCoords, SnowHighlight );

						if( ConditionData._Drought > 0.0f || SnowHighlight > 0.0f )
						{
							ShadowTerm = lerp( ShadowTerm + 0.4f , ShadowTerm , ShadowTerm );
						}
					}
				#else
					float3 ReorientedNormal = ReorientNormal( Normal, DetailNormal );
					float3 ShadingNormal = ReorientedNormal;
				#endif

				float3 Diffuse = SoftLight( DetailDiffuse.rgb, ColorMap, ( 1 - DetailMaterial.r ) * COLORMAP_OVERLAY_STRENGTH );

				// flattened normal to keep "wet" reflections flat and so darken terrain shadow (by sun direction)
				Diffuse *= lerp( 1.0f, saturate( 0.2f + saturate( dot( ShadingNormal, ToTerrainSunnySunDir ) ) / max( dot( ReorientedNormal, ToTerrainSunnySunDir ), 0.001f ) ), WaterMask );

				#ifdef TERRAIN_COLOR_OVERLAY
					LerpBorderColorWithFogOfWarAlphaValue( Diffuse, FogOfWarAlphaValue, BorderColor, BorderPreLightingBlend );
					#ifdef TERRAIN_FLAT_MAP_LERP
						float3 FlatColor;
						GetBorderColorAndBlendGameLerp( Input.WorldSpacePos.xz, FlatMap,
							FlatColor, BorderPreLightingBlend, BorderPostLightingBlend,
							FlatMapLerp, ConditionData._DivergentRites );

						FlatMap = lerp( FlatMap, FlatColor,
							saturate( BorderPreLightingBlend + BorderPostLightingBlend ) );
					#endif
					float4 HighlightColor = GetHighlightColor( ColorMapCoords );
					ApplyHighlightColor( Diffuse, HighlightColor );
					CompensateWhiteHighlightColor( Diffuse, HighlightColor, SnowHighlight );
				#endif

				SMaterialProperties MaterialProps = GetMaterialProperties(
					Diffuse,
					ReorientedNormal,
					DetailMaterial.a,
					DetailMaterial.g,
					DetailMaterial.b
				);

				SLightingProperties LightingProps = GetMapLightingProperties( Input.WorldSpacePos, ShadowTerm );
				#ifdef TERRAIN_FLAT_MAP_LERP
					LightingProps._LightIntensity = lerp( TERRAIN_SUNNY_SUN_COLOR * TERRAIN_SUNNY_SUN_INTENSITY, FlatMapLerpSunIntensity * SunDiffuse, FlatMapLerp );
					LightingProps._CubemapIntensity =  lerp( DefaultEnvironmentCubemapIntensity * TERRAIN_SUNNY_IBL_SCALE, FlatMapLerpCubemapIntensity , FlatMapLerp );
					LightingProps._ToLightDir = lerp( ToTerrainSunnySunDir, ToSunDir , FlatMapLerp );
				#endif

				// Calculate combined shadow mask from clouds and shadow tint
				float CloudMask = 0.0f;
				float3 FinalColor = vec3( 0.0f );
				if( !IsFullyColorOverlay )
				{
					CloudMask = GetCloudShadowMask( Input.WorldSpacePos.xz, FogOfWarAlphaValue );
					FinalColor = CalculateTerrainDualScenarioLighting( LightingProps, MaterialProps, TERRAIN_SUNNY_NORMAL_STRENGTH, TERRAIN_OVERCAST_NORMAL_STRENGTH, CloudMask, EnvironmentMap );
					// Apply shadow tint with cloud interaction for terrain
					FinalColor = ApplyTerrainShadowTintWithClouds( FinalColor, Input.WorldSpacePos.xz, CloudMask, ShadowTerm, ReorientedNormal, Normal );
					float BlendAmount = ( 1.0f - ColorDarken ) * CloudMask; // Combine color mask with cloud coverage
					FinalColor.rgb = ApplyOvercastContrast( FinalColor, BlendAmount );
				}

				#ifdef TERRAIN_COLOR_OVERLAY
				 	float NdotL = saturate( dot( MaterialProps._Normal, LightingProps._ToLightDir ) ) + 1e-5;
					BorderColor *= lerp( max( _WaterZoomedInZoomedOutFactor - 0.4f, 0.4f ), 1.0f, NdotL );
					FinalColor.rgb = lerp( FinalColor.rgb, BorderColor, BorderPostLightingBlend );
					ApplyDivergentRitesColor( ColorMapCoords, FinalColor, ConditionData );
				
					ApplyHighlightColor( FinalColor.rgb, HighlightColor, 0.25f );
					ApplyDiseaseDiffuse( FinalColor, ColorMapCoords );
					ApplyLegendDiffuse( FinalColor, ColorMapCoords );
				#endif

				#ifndef UNDERWATER
					if( !IsFullyColorOverlay )
					{
						FinalColor = ApplyFogOfWar( FinalColor, Input.WorldSpacePos, FogOfWarAlpha );
						FinalColor = ApplyMapDistanceFogWithoutFoW( FinalColor, Input.WorldSpacePos );
					}	
				#endif

				#ifdef TERRAIN_FLAT_MAP_LERP
					float Blend = CalculatePaperTransitionBlend( ColorMapCoords, FlatMapLerp );
					FlatMap = ApplyFlatMapBrightnessAdjustment( FlatMap );
					if ( FlatMapLerp > 0.0f )
					{
						ApplyGoldenFlatMap( FlatMap, FlatMapAlpha, Input.WorldSpacePos );
					}
					FinalColor = lerp( FinalColor, FlatMap, Blend );
				#endif

				float Alpha = 1.0f;
				#ifdef UNDERWATER
					Alpha = CompressWorldSpace( Input.WorldSpacePos );
				#endif

				#ifdef TERRAIN_DEBUG
					TerrainDebug( FinalColor, Input.WorldSpacePos );
				#endif
				// DebugReturn( FinalColor, MaterialProps, LightingProps, EnvironmentMap );
				return float4( FinalColor, Alpha );
			}
		]]
	}

	MainCode PixelShaderLowSpec
	{
		Input = "VS_OUTPUT_PDX_TERRAIN_LOW_SPEC"
		Output = "PDX_COLOR"
		Code
		[[
			PDX_MAIN
			{
				// MOD(COTC)
				return float4( 0, 0, 0, 0 );
				// END MOD
				float FullColorOverlayFactor = 0.0f;
				bool IsFullyColorOverlay = false;

				const float2 ColorMapCoords = Input.WorldSpacePos.xz * WorldSpaceToTerrain0To1;
				CheckClipNeeded( Input.WorldSpacePos.y, ColorMapCoords, _StartColorOverlayHeightBlend);

				float3 DetailDiffuse = Input.DetailDiffuse;
				float4 DetailMaterial = Input.DetailMaterial;
				float3 ColorMap = Input.ColorMap;
				float3 FlatMap = Input.FlatMap;
				float3 Normal = Input.Normal;

				#ifdef TERRAIN_COLOR_OVERLAY
					float3 BorderColor;
					float BorderPreLightingBlend;
					float BorderPostLightingBlend;
					float DivergentRites = SampleProvinceDivergentRitesEffectMask( ColorMapCoords );
					GetBorderColorAndBlendGame( Input.WorldSpacePos.xz, FlatMap, BorderColor, BorderPreLightingBlend, BorderPostLightingBlend, DivergentRites );

					FullColorOverlayFactor = BorderPreLightingBlend + BorderPostLightingBlend;
					FullColorOverlayFactor *= _FullyColorOverlayHeightBlend * _EnabledTerrainCulling;
				#endif
				if ( FullColorOverlayFactor > 0.99f )
				{
					IsFullyColorOverlay = true;
				}

				float SnowHighlight = 0.0f;
				#ifndef UNDERWATER
					DetailDiffuse = ApplyDynamicMasksDiffuse( DetailDiffuse, Normal, ColorMapCoords );
				#endif

				float3 Diffuse = SoftLight( DetailDiffuse.rgb, ColorMap, ( 1 - DetailMaterial.r ) * COLORMAP_OVERLAY_STRENGTH );

				#ifdef TERRAIN_COLOR_OVERLAY
					float FogOfWarAlphaValue = PdxTex2D( FogOfWarAlpha, ColorMapCoords).r;
					LerpBorderColorWithFogOfWarAlphaValue( Diffuse, FogOfWarAlphaValue, BorderColor, BorderPreLightingBlend );

					#ifdef TERRAIN_FLAT_MAP_LERP
						float3 FlatColor;
						GetBorderColorAndBlendGameLerp( Input.WorldSpacePos.xz, FlatMap,
							FlatColor, BorderPreLightingBlend, BorderPostLightingBlend,
							FlatMapLerp, DivergentRites );
						FlatMap = lerp( FlatMap, FlatColor,
							saturate( BorderPreLightingBlend + BorderPostLightingBlend ) );
					#endif
				#endif

				float3 FinalColor = vec3( 0.0f );
				SMaterialProperties MaterialProps = GetMaterialProperties(
					Diffuse,
					Normal,
					DetailMaterial.a,
					DetailMaterial.g,
					DetailMaterial.b
				);
				float ShadowTerm = 1.0f;
				SLightingProperties LightingProps = GetMapLightingProperties( Input.WorldSpacePos, ShadowTerm );
				if( !IsFullyColorOverlay )
				{
					FinalColor = CalculateTerrainSunLightingLowSpec( MaterialProps, LightingProps );
				}

				#ifdef TERRAIN_COLOR_OVERLAY
					FinalColor.rgb = lerp( FinalColor.rgb, BorderColor, BorderPostLightingBlend );
				#endif

				#ifdef TERRAIN_COLOR_OVERLAY
					ApplyDivergentRites( ColorMapCoords, FinalColor, DivergentRites, 0.0f );
					float4 HighlightColor = GetHighlightColor( ColorMapCoords );
					ApplyHighlightColor( FinalColor.rgb, HighlightColor );
					CompensateWhiteHighlightColor( FinalColor.rgb, HighlightColor, SnowHighlight );
				#endif

				#ifdef TERRAIN_FLAT_MAP_LERP
					FinalColor = lerp( FinalColor, FlatMap, FlatMapLerp );
				#endif

				#ifndef UNDERWATER
					if( !IsFullyColorOverlay )
					{
						FinalColor = ApplyFogOfWar( FinalColor, Input.WorldSpacePos, FogOfWarAlpha );
						FinalColor = ApplyMapDistanceFog( FinalColor, Input.WorldSpacePos, FogOfWarAlpha );
					}
				#endif

				float Alpha = 1.0f;
				#ifdef UNDERWATER
					Alpha = CompressWorldSpace( Input.WorldSpacePos );
				#endif

				#ifdef TERRAIN_DEBUG
					TerrainDebug( FinalColor, Input.WorldSpacePos );
				#endif

				DebugReturn( FinalColor, MaterialProps, LightingProps, EnvironmentMap );
				return float4( FinalColor, Alpha );
			}
		]]
	}

	MainCode PixelShaderFlatMap
	{
		Input = "VS_OUTPUT_PDX_TERRAIN"
		Output = "PDX_COLOR"
		Code
		[[
			PDX_MAIN
			{
				// MOD(COTC)
				return float4( 0, 0, 0, 0 );
				// END MOD
				#ifdef TERRAIN_SKIRT
					return float4( 0, 0, 0, 0 );
				#endif

				clip( vec2( 1.0f ) - Input.WorldSpacePos.xz * WorldSpaceToTerrain0To1 );

				float2 ColorMapCoords = Input.WorldSpacePos.xz * WorldSpaceToTerrain0To1;
				float4 FlatMap = PdxTex2D( FlatMapTexture, float2( ColorMapCoords.x, 1.0 - ColorMapCoords.y ) ).rgba;


				#ifdef TERRAIN_COLOR_OVERLAY
					EffectIntensities ConditionData;
					SampleProvinceEffectsMask( ColorMapCoords, ConditionData );

					float3 BorderColor;
					float BorderPreLightingBlend;
					float BorderPostLightingBlend;

					GetBorderColorAndBlendGameLerp( Input.WorldSpacePos.xz, FlatMap.rgb,
						BorderColor, BorderPreLightingBlend, BorderPostLightingBlend,
						1.0f, ConditionData._DivergentRites );

					FlatMap.rgb = lerp( FlatMap.rgb, BorderColor,
						saturate( BorderPreLightingBlend + BorderPostLightingBlend ) );

				#endif

				float3 FinalColor = FlatMap.rgb;
				#ifdef TERRAIN_COLOR_OVERLAY
					float4 HighlightColor = GetHighlightColor( ColorMapCoords );
					ApplyDivergentRitesFlatMapColor( ColorMapCoords, FinalColor, ConditionData );
					ApplyHighlightColor( FinalColor, HighlightColor, 0.5f );
				#endif

				#ifdef TERRAIN_DEBUG
					TerrainDebug( FinalColor, Input.WorldSpacePos );
				#endif

				FinalColor = ApplyFlatMapBrightnessAdjustment( FinalColor );

				#ifdef TERRAIN_FLATMAP_LIGHTING
					ApplyGoldenFlatMap( FinalColor, FlatMap.a, Input.WorldSpacePos );
				#endif

				// Make flatmap transparent based on the SurroundFlatMapMask
				float SurroundMapAlpha = 1 - PdxTex2D( SurroundFlatMapMask, float2( ColorMapCoords.x, 1.0 - ColorMapCoords.y ) ).b;
				SurroundMapAlpha *= FlatMapLerp;

				return float4( FinalColor.rgb, SurroundMapAlpha );
			}
		]]
	}
}


# MOD(COTC)
BlendState BlendStateCotcInvisible
{
	BlendEnable = yes
	SourceBlend = "SRC_ALPHA"
	DestBlend = "INV_SRC_ALPHA"
}

DepthStencilState DepthStencilCotcInvisible
{
	DepthWriteEnable = no
}
# END MOD

Effect PdxTerrain
{
	VertexShader = "VertexShader"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShader"

	Defines = { "TERRAIN_FLAT_MAP_LERP" }
}

Effect PdxTerrainLowSpec
{
	VertexShader = "VertexShaderLowSpec"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderLowSpec"
}

Effect PdxTerrainSkirt
{
	VertexShader = "VertexShaderSkirt"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShader"
	Defines = { "TERRAIN_SKIRT" }
}

Effect PdxTerrainLowSpecSkirt
{
	VertexShader = "VertexShaderLowSpecSkirt"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderLowSpec"
	Defines = { "TERRAIN_SKIRT" }
}

### FlatMap Effects

BlendState BlendStateAlpha
{
	BlendEnable = yes
	SourceBlend = "SRC_ALPHA"
	DestBlend = "INV_SRC_ALPHA"
}

Effect PdxTerrainFlat
{
	VertexShader = "VertexShader"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderFlatMap"

	Defines = { "TERRAIN_FLAT_MAP" "TERRAIN_FLATMAP_LIGHTING" }
}

Effect PdxTerrainFlatSkirt
{
	VertexShader = "VertexShaderSkirt"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderFlatMap"

	Defines = { "TERRAIN_FLAT_MAP" "TERRAIN_SKIRT" }
}

# Low Spec flat map the same as regular effect
Effect PdxTerrainFlatLowSpec
{
	VertexShader = "VertexShader"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderFlatMap"

	Defines = { "TERRAIN_FLAT_MAP" }
}

Effect PdxTerrainFlatLowSpecSkirt
{
	VertexShader = "VertexShaderSkirt"
	BlendState = BlendStateCotcInvisible
	DepthStencilState = DepthStencilCotcInvisible
	PixelShader = "PixelShaderFlatMap"

	Defines = { "TERRAIN_FLAT_MAP" "TERRAIN_SKIRT" }
}
