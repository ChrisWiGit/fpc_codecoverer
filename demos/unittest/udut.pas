Unit udut;

{$MODE ObjFPC}{$H+}

Interface

Uses
 Classes, SysUtils;

Type

  (*
   * The class that is beeing tested
   *)

  { TDut }

  TDut = Class
  private
  public
    Constructor Create; virtual;
    Destructor Destroy; override;
    Function Method1: Integer;
    Function Method2(a: integer): integer;
    Function Method3(a, b: integer): Integer;
  End;

Implementation

{ TDut }

Constructor TDut.Create;
Begin

End;

Destructor TDut.Destroy;
Begin
  Inherited Destroy;
End;

Function TDut.Method1: Integer;
Begin
  result := 42;
End;

Function TDut.Method2(a: integer): integer;
Begin
  result := a + 1;
End;

Function TDut.Method3(a, b: integer): Integer;
Begin
  result := a + b;
End;

End.

