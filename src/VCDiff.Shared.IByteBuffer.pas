unit VCDiff.Shared.IByteBuffer;

interface
uses
  System.Types, System.SysUtils;

type
  IByteBuffer = interface
    function GetPosition: Int64;
    procedure SetPosition(const Value: Int64);
    function Size: Int64;
    function CanRead: Boolean;

    function ReadBytes(const Len: Integer): TBytes;
    function ReadByte: Byte;
    function PeekBytes(const Len: Integer): TBytes;
    function PeekByte: Byte;
    procedure Skip(const Len: Integer);
    procedure Next;
    procedure BufferAll;

    property Position: Int64 read GetPosition write SetPosition;
  end;


implementation

end.
