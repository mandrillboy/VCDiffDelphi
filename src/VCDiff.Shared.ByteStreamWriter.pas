unit VCDiff.Shared.ByteStreamWriter;

interface
uses
  System.Types, System.Classes, System.SysUtils, System.IOUtils;

type
  TByteStreamWriter = class
  private
    FBuffer: TStream;
    FIsLittle: Boolean;

    class function ReverseBytes(const B: TBytes): TBytes; static;

  public
    /// <summary>
    /// Wrapper class for writing to streams
    /// with a little bit easier functionality
    /// also detects whether it is little endian
    /// to encode into BE properly
    /// </summary>
    /// <param name="s"></param>
    constructor Create(const AStream: TStream); virtual;
    destructor Destroy; override;

    function ToArray: TBytes;
    function Position: Int64;
    procedure WriteByte(const b: Byte);
    procedure WriteBytes(const b: TBytes);
    procedure WriteUInt16(const s: Word);
    procedure WriteUInt32(const i: Cardinal);
    procedure WriteFloat(const f: Single);
    procedure WriteDouble(const d: Double);
  end;

implementation

{ TByteStreamWriter }

constructor TByteStreamWriter.Create(const AStream: TStream);
begin
  FBuffer := AStream;
  FIsLittle := (PlatformEndian = TEndian.Little);
end;

destructor TByteStreamWriter.Destroy;
begin
//  FBuffer.Free;
  inherited;
end;

function TByteStreamWriter.Position: Int64;
begin
  Result := FBuffer.Position;
end;

class function TByteStreamWriter.ReverseBytes(const B: TBytes): TBytes;
var
  Len: Integer;
begin
  Len := Length(B);
  SetLength(Result, Len);
  for var I := 0 to Len-1 do
    Result[I] := B[Len-I-1];
end;

function TByteStreamWriter.ToArray: TBytes;
var
  OriginalPosition: Int64;
begin
  SetLength(Result, FBuffer.Size);
  OriginalPosition := FBuffer.Position;
  FBuffer.Position := 0;
  FBuffer.Read(Result, FBuffer.Size);
  FBuffer.Position := OriginalPosition;
end;

procedure TByteStreamWriter.WriteByte(const b: Byte);
begin
  FBuffer.Write(b, 1);
end;

procedure TByteStreamWriter.WriteBytes(const b: TBytes);
begin
  FBuffer.Write(b, 0, Length(b));
end;

procedure TByteStreamWriter.WriteDouble(const d: Double);
var
  bytes: TBytes;
begin
  TBitConverter.From(d, bytes);

  if (FIsLittle) then
  begin
    bytes := ReverseBytes(bytes);
  end;

  WriteBytes(bytes);
end;

procedure TByteStreamWriter.WriteFloat(const f: Single);
var
  bytes: TBytes;
begin
  TBitConverter.From(f, bytes);

  if (FIsLittle) then
  begin
    bytes := ReverseBytes(bytes);
  end;

  WriteBytes(bytes);
end;

procedure TByteStreamWriter.WriteUInt16(const s: Word);
var
  bytes: TBytes;
begin
  TBitConverter.From(s, bytes);

  if (FIsLittle) then
  begin
    bytes := ReverseBytes(bytes);
  end;

  WriteBytes(bytes);
end;

procedure TByteStreamWriter.WriteUInt32(const i: Cardinal);
var
  bytes: TBytes;
begin
  TBitConverter.From(i, bytes);

  if (FIsLittle) then
  begin
    bytes := ReverseBytes(bytes);
  end;

  WriteBytes(bytes);
end;

end.
