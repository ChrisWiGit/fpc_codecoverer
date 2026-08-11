Unit Unit2;

{$MODE ObjFPC}{$H+}

Interface

Uses
 Classes, SysUtils;

Type

  { TBubb }

  TBubb = Class
  public
    Class Procedure A;
  End;

Procedure Methode3;

Implementation

Procedure Methode3;
Begin
  sleep(42);
End;

{ TBubb }

Class Procedure TBubb.A;
Begin
  sleep(17);
End;

End.

