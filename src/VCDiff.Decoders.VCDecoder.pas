unit VCDiff.Decoders.VCDecoder;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Decoders.CustomCodeTableDecoder,
  VCDiff.Shared.ByteStreamWriter, VCDiff.Shared.ByteStreamReader, VCDiff.Shared.IByteBuffer,
  VCDiff.Includes.Include;

type
  TVCDecoder = class
  private
    FOutputStream: TByteStreamWriter;
    FDelta: IByteBuffer;
    FDict: IByteBuffer;
    FCustomTable: TCustomCodeTableDecoder;
    FGoogleVersion: Boolean;
    FIsStarted: Boolean;

    class var MagicBytes: TBytes;
    class constructor Create;
  public
    /// <summary>
    /// Dict is the dictionary file
    /// Delta is the diff file
    /// Sout is the stream for output
    /// </summary>
    /// <param name="dict">Dictionary</param>
    /// <param name="delta">Target file / Diff / Delta file</param>
    /// <param name="sout">Output Stream</param>
    constructor Create(const ADictionary, ADelta, AOutputStream: TStream); overload; virtual;
    constructor Create(const ADictionary, ADelta: IByteBuffer; const AOutputStream: TStream); overload; virtual;
    destructor Destroy; override;

    /// <summary>
    /// Call this before calling decode
    /// This expects at least the header part of the delta file
    /// is available in the stream
    /// </summary>
    /// <returns></returns>
    function Start: TVCDiffResult;

    /// <summary>
    /// Use this after calling Start
    /// Each time the decode is called it is expected
    /// that at least 1 Window header is available in the stream
    /// </summary>
    /// <param name="bytesWritten">bytes decoded for all available windows</param>
    /// <returns></returns>
    function Decode(var ABytesWritten: Int64): TVCDiffResult;

    property IsSDHCFormat: Boolean read FgoogleVersion;
    property IsStarted: Boolean read FisStarted;
  end;

implementation
uses
  VCDiff.Decoders.BodyDecoder, VCDiff.Decoders.WindowDecoder;

{ TVCDecoder }

class constructor TVCDecoder.Create;
begin
  MagicBytes := [$D6, $C3, $C4, $00, $00];
end;

constructor TVCDecoder.Create(const ADictionary, ADelta: IByteBuffer; const AOutputStream: TStream);
begin
  FDelta := ADelta;
  FDict := ADictionary;
  FOutputStream := TByteStreamWriter.Create(AOutputStream);
  FIsStarted := False;
end;

function TVCDecoder.Decode(var ABytesWritten: Int64): TVCDiffResult;
var
  WindowDecoder: TWindowDecoder;
  BodyDecoder: TBodyDecoder;
begin
  ABytesWritten := 0;

  if (not FIsStarted) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  Result := TVCDiffResult.SUCCESS;

  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  while (FDelta.CanRead) do
  begin

    //delta is streamed in order aka not random access
    WindowDecoder := TWindowDecoder.Create(FDict.Size, FDelta);
    try
      if (WindowDecoder.Decode(FGoogleVersion)) then
      begin
        BodyDecoder := TBodyDecoder.Create(WindowDecoder, FDict, FDelta, FOutputStream);
        try
          if (FGoogleVersion) and (WindowDecoder.AddRunLength = 0) and (WindowDecoder.AddressesForCopyLength = 0) and (WindowDecoder.InstructionAndSizesLength > 0) then
          begin
            //interleaved
            //decodedinterleave actually has an internal loop for waiting and streaming the incoming rest of the interleaved window
            Result := BodyDecoder.DecodeInterleave;

            if (Result <> TVCDiffResult.SUCCESS) and (Result <> TVCDiffResult.EOD) then
            begin
              Exit;
            end;

            ABytesWritten := ABytesWritten + BodyDecoder.Decoded;
          end

          //technically add could be 0 if it is all copy instructions
          //so do an or check on those two
          else
          begin
            if (FGoogleVersion) and (WindowDecoder.AddRunLength > 0) or (WindowDecoder.AddressesForCopyLength > 0) and (WindowDecoder.InstructionAndSizesLength > 0) then
            begin
              //not interleaved
              //expects the full window to be available
              //in the stream

              Result := BodyDecoder.Decode;

              if (Result <> TVCDiffResult.SUCCESS) then
              begin
                Exit;
              end;

              ABytesWritten := ABytesWritten + BodyDecoder.Decoded;
            end
            else
            begin
              if (not FGoogleVersion) then
              begin
                //not interleaved
                //expects the full window to be available
                //in the stream
                Result := BodyDecoder.Decode;

                if (Result <> TVCDiffResult.SUCCESS) then
                begin
                  Exit;
                end;

                ABytesWritten := ABytesWritten + BodyDecoder.Decoded;
              end
              else
              begin
                //invalid file
                Result := TVCDiffResult.ERRROR;
                Exit;
              end;
            end;
          end;
        finally
          BodyDecoder.Free;
        end;
      end
      else
      begin
        Result := TVCDiffResult(WindowDecoder.ReturnCode);
      end;
    finally
      WindowDecoder.Free;
    end;

  end;
end;

destructor TVCDecoder.Destroy;
begin
  FOutputStream.Free;
  inherited;
end;

function TVCDecoder.Start: TVCDiffResult;
var
  V, C, D, Version, Hdr: Byte;
begin
  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  V := FDelta.ReadByte;

  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  C := FDelta.ReadByte;

  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  D := FDelta.ReadByte;

  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  Version := FDelta.ReadByte;

  if (not FDelta.CanRead) then
  begin
    Result := TVCDiffResult.EOD;
    Exit;
  end;

  Hdr := FDelta.ReadByte;

  if (V <> MagicBytes[0]) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  if (C <> MagicBytes[1]) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  if (D <> MagicBytes[2]) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  if (Version <> $00) and (Version <> Byte('S')) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  //compression not supported
  if ((Hdr and Integer(TVCDiffCodeFlags.VCDDECOMPRESS)) <> 0) then
  begin
    Result := TVCDiffResult.ERRROR;
    Exit;
  end;

  //custom code table!
  if ((Hdr and Integer(TVCDiffCodeFlags.VCDCODETABLE)) <> 0) then
  begin
    if (not FDelta.CanRead) then
    begin
      Result := TVCDiffResult.EOD;
      Exit;
    end;


    //try decoding the custom code table
    //since we don't support the compress the next line should be the length of the code table
    FCustomTable := TCustomCodeTableDecoder.Create;
    Result := FCustomTable.Decode(FDelta);

    if (Result <> TVCDiffResult.SUCCESS) then Exit;
  end;

  FGoogleVersion := Version = Byte('S');
  FIsStarted := True;

  //buffer all the dictionary up front
  FDict.BufferAll;

  Result := TVCDiffResult.SUCCESS;
end;

constructor TVCDecoder.Create(const ADictionary, ADelta, AOutputStream: TStream);
begin
  FDelta := TByteStreamReader.Create(ADelta);
  FDict := TByteStreamReader.Create(ADictionary);
  FOutputStream := TByteStreamWriter.Create(AOutputStream);
  FIsStarted := False;
end;

end.
