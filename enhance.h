static CIImage *enhance(CIImage *original,BOOL denoise,int scale){
 CGRect area=original.extent;
 CIImage *pic=original;
 if(denoise)pic=[pic imageByApplyingFilter:@"CINoiseReduction" withInputParameters:@{@"inputNoiseLevel":@0.022,@"inputSharpness":@0.25}];
 CIImage *base=pic;
 pic=[[pic imageByClampingToExtent] imageByApplyingFilter:@"CIUnsharpMask" withInputParameters:@{@"inputRadius":@1.25,@"inputIntensity":@0.44}];
 CIImage *mask=[[base imageByClampingToExtent] imageByApplyingFilter:@"CIMorphologyMaximum" withInputParameters:@{@"inputRadius":@2}];
 mask=[mask imageByApplyingFilter:@"CIColorControls" withInputParameters:@{@"inputSaturation":@0,@"inputContrast":@3,@"inputBrightness":@0.05}];
 mask=[mask imageByApplyingFilter:@"CIGaussianBlur" withInputParameters:@{@"inputRadius":@1}];
 pic=[base imageByApplyingFilter:@"CIBlendWithMask" withInputParameters:@{@"inputBackgroundImage":pic,@"inputMaskImage":mask}];
 pic=[[pic imageByCroppingToRect:area] imageByApplyingFilter:@"CILanczosScaleTransform" withInputParameters:@{@"inputScale":@(scale),@"inputAspectRatio":@1}];
 return [pic imageByApplyingFilter:@"CISharpenLuminance" withInputParameters:@{@"inputSharpness":@0.25}];
}
