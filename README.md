# open-vcdiff Delphi implementation

This is a Delphi translation of the [C# Implementation of VCDiff](https://github.com/Metric/VCDiff). This implementation should be functionally identical to the C# version of this library, and all memory leaks associated with Delphi not having a like-for-like garbage collector with C# have been eliminated.

## Requirements
Should be able to compile with most XE versions of Delphi.

# Encoding Data
The dictionary must be a file or data that is already in memory. The file must be fully read in first in order to encode properly. This is just how the algorithm works for VCDiff. The encode function is blocking.

```
procedure DoEncode;
var
  Output, Dict, Target: TStream;
  Coder: TVCCoder;
  Res: TVCDiffResult;
begin
  Output := TFile.Create('...some output path');
  Dict := TFile.OpenRead('...dictionary / old file path');
  Target := TFile.OpenRead('...target data / new data path');
  Coder := TVCCoder.Create(Dict, Target, Output);
  try

    Res := Coder.Encode; //encodes with no checksum and not interleaved

    if (Res <> TVCDiffResult.SUCCESS) then raise Exception.Create('Error');
  finally
    Coder.Free;
    Target.Free;
    Dict.Free;
    Output.Free;
  end;
end;
```

Encoding with checksum or interleaved or both
```
var interleaved := True;
var checksum := False;

Coder.Encode(interleaved, checksum);

var checksum := True;
Coder.Encode(interleaved, checksum);
```

Modifying the default chunk size for windows

```
var WindowSize := 2; //in Megabytes. The default is 1MB window chunks.

Coder := TVCCoder.Create(Dict, Target, Output, WindowSize)
```

Modifying the default minimum copy encode size. Which means the match must be >= MinBlockSize in order to qualify as match for copying from dictionary file.
```
TChunkEncoder.MinBlockSize := 16; 
//Default is 32 bytes. Lowering this can improve the delta compression for small files. 
//Please keep it a power of 2.
//Anything lower than 2 or BlockHash.BlockSize is ignored.

```

Modifying the default BlockSize for hashing
```
TBlockHash.BlockSize := 32; 
//increasing this for large files with lots of similar data can improve results.
//the default is 16. Please keep it a power of two. 
//Lowering it for small files can also improve results. 
//Anything lower than 2 will be ignored.
```

# Decoding Data
The dictionary must be a file or data that is already in memory. The file must be fully read in first in order to decode properly. This is just how the algorithm works for VCDiff.

Due note the interleaved version of a delta file is meant for streaming and it is supported by the decoder already. However, non-interleaved expects access for reading the full delta file at one time. The delta file is still streamed, but must be able to read fully in sequential order.

```
procedure DoDecode;
var
  Output, Dict, Target: TStream;
  Coder: TVCCoder;
  Decoder: TVCDecoder;
  Res: TVCDiffResult;
  BytesWritten: Int64;
begin
  Output := TFile.Create('...some output path');
  Dict := TFile.OpenRead('..dictionary / old file path');
  Target := TFile.OpenRead('..delta encoded part');
  Decoder := TVCDecoder.Create(Dict, Target, Output);
  try
    //You must call decoder.Start() first. The header of the delta file must be available before calling decoder.Start()
    Res := Decoder.Start;
    if (Res <> TVCDiffResult.SUCCESS) then raise EAbort.Create('Error Message');

    BytesWritten := 0;
    Res := Decoder.Decode(BytesWritten);

    if (Res <> TVCDiffResult.SUCCESS) then raise EAbort.Create('Error Decoding');
  finally
    Decoder.Free;
    Target.Free;
    Dict.Free;
    Output.Free;
  end;
end;

```
