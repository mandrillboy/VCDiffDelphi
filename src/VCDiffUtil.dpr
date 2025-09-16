program VCDiffUtil;

{$APPTYPE CONSOLE}

{$R *.res}

uses
  Winapi.Windows,
  System.Classes,
  System.SysUtils,
  System.StrUtils,
  System.IOUtils,
  System.Hash,
  VCDiff.Shared.AddressCache in 'VCDiff.Shared.AddressCache.pas',
  VCDiff.Shared.Adler32 in 'VCDiff.Shared.Adler32.pas',
  VCDiff.Shared.ByteBuffer in 'VCDiff.Shared.ByteBuffer.pas',
  VCDiff.Shared.ByteStreamReader in 'VCDiff.Shared.ByteStreamReader.pas',
  VCDiff.Shared.ByteStreamWriter in 'VCDiff.Shared.ByteStreamWriter.pas',
  VCDiff.Shared.Checksum in 'VCDiff.Shared.Checksum.pas',
  VCDiff.Shared.CodeTable in 'VCDiff.Shared.CodeTable.pas',
  VCDiff.Shared.IByteBuffer in 'VCDiff.Shared.IByteBuffer.pas',
  VCDiff.Shared.VarIntBE in 'VCDiff.Shared.VarIntBE.pas',
  VCDiff.Includes.Include in 'VCDiff.Includes.Include.pas',
  VCDiff.Encoders.BlockHash in 'VCDiff.Encoders.BlockHash.pas',
  VCDiff.Encoders.ChunkEncoder in 'VCDiff.Encoders.ChunkEncoder.pas',
  VCDiff.Encoders.InstructionMap in 'VCDiff.Encoders.InstructionMap.pas',
  VCDiff.Encoders.RollingHash in 'VCDiff.Encoders.RollingHash.pas',
  VCDiff.Encoders.VCCoder in 'VCDiff.Encoders.VCCoder.pas',
  VCDiff.Encoders.WindowEncoder in 'VCDiff.Encoders.WindowEncoder.pas',
  VCDiff.Decoders.BodyDecoder in 'VCDiff.Decoders.BodyDecoder.pas',
  VCDiff.Decoders.CustomCodeTableDecoder in 'VCDiff.Decoders.CustomCodeTableDecoder.pas',
  VCDiff.Decoders.InstructionDecoder in 'VCDiff.Decoders.InstructionDecoder.pas',
  VCDiff.Decoders.VCDecoder in 'VCDiff.Decoders.VCDecoder.pas',
  VCDiff.Decoders.WindowDecoder in 'VCDiff.Decoders.WindowDecoder.pas';

var
  Path: string;
  Output, Dict, Target: TStream;
  Coder: TVCCoder;
  Decoder: TVCDecoder;
  Res: TVCDiffResult;
  BytesWritten: Int64;
  TickStart: UInt64;
  EncodeOrDecode, DictionaryFile, TargetFile, DeltaFile: string;
begin
  try
    EncodeOrDecode := ParamStr(1);
    DictionaryFile := ParamStr(2);
    TargetFile := ParamStr(3);
    DeltaFile := ParamStr(4);

    if not MatchText(EncodeOrDecode, ['encode', 'decode']) then raise Exception.Create('Specify encode or decode');

    TickStart := GetTickCount64;

    Output := nil;
    Dict := nil;
    Target := nil;
    Coder := nil;
    Decoder := nil;
    try
      if SameText(EncodeOrDecode, 'encode') then
      begin
        Output := TFile.Create(TPath.Combine(Path, DeltaFile));
        Dict := TFile.OpenRead(TPath.Combine(Path, DictionaryFile));
        Target := TFile.OpenRead(TPath.Combine(Path, TargetFile));

        Coder := TVCCoder.Create(Dict, Target, Output);

        Res := Coder.Encode; //encodes with no checksum and not interleaved

        if (Res <> TVCDiffResult.SUCCESS) then raise Exception.Create('Error');

        WriteLn('Patch Generated in ' + FormatFloat('#,##0', GetTickCount64 - TickStart) + 'ms');
      end
      else
      begin
        Output := TFile.Create(TPath.Combine(Path, TargetFile));
        Dict := TFile.OpenRead(TPath.Combine(Path, DictionaryFile));
        Target := TFile.OpenRead(TPath.Combine(Path, DeltaFile));

        Decoder := TVCDecoder.Create(Dict, Target, Output);

        //You must call decoder.Start() first. The header of the delta file must be available before calling decoder.Start()
        Res := Decoder.Start;
        if (Res <> TVCDiffResult.SUCCESS) then raise EAbort.Create('Error Message');

        BytesWritten := 0;
        Res := Decoder.Decode(BytesWritten);

        if (Res <> TVCDiffResult.SUCCESS) then raise EAbort.Create('Error Decoding');

        WriteLn('Pached in ' + FormatFloat('#,##0', GetTickCount64 - TickStart) + 'ms');
      end;

    finally
      Decoder.Free;
      Coder.Free;
      Output.Free;
      Dict.Free;
      Target.Free;
    end;

  except
    on E: Exception do
      Writeln(E.ClassName, ': ', E.Message);
  end;
end.
