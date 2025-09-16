unit VCDiff.Shared.Checksum;

interface
uses
  System.Classes, System.SysUtils, VCDiff.Shared.Adler32;

type
  TChecksum = class
  public
    class function ComputeAdler32(const Buffer: TBytes): Cardinal; static;
    class function UpdateAdler32(const Partial: Cardinal; const Buffer: TBytes): Int64; static;
  end;

implementation

{ TChecksum }

class function TChecksum.ComputeAdler32(const Buffer: TBytes): Cardinal;
begin
  Result := TAdler32.Hash(0, Buffer);
end;

class function TChecksum.UpdateAdler32(const Partial: Cardinal; const Buffer: TBytes): Int64;
begin
  Result := TAdler32.Hash(Partial, Buffer);
end;

end.
