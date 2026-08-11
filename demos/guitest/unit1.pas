Unit Unit1;

{$MODE objfpc}{$H+}

Interface

Uses
 Classes, SysUtils, Forms, Controls, Graphics, Dialogs, StdCtrls;

Type

  { TForm1 }

  TForm1 = Class(TForm)
    Button1: TButton;
    Button2: TButton;
    Procedure Button1Click(Sender: TObject);
    Procedure Button2Click(Sender: TObject);
  private

  public

  End;

Var
  Form1: TForm1;

Implementation

Uses Unit2;

{$R *.lfm}

Procedure Methode1;
Begin
  sleep(5);
End;

Procedure Methode2;
Begin
  sleep(7);
End;

{ TForm1 }

Procedure TForm1.Button1Click(Sender: TObject);
  Procedure IchBinEineGenesteteProcedure();
  Begin
    sleep(1);
  End;
Var
  a: integer;
Begin
  a := 0;
  Sleep(30);
  Methode1;
  Sleep(15);
  Methode2;
  Sleep(10);
  IchBinEineGenesteteProcedure;
  Sleep(5);
  Methode3;
  Sleep(26);
  TBubb.A;
  If a = 0 Then Methode1;
  If a <> 0 Then Methode1;
  If a = 3 Then Begin
    Methode1;
  End;
  If a = 3 Then Begin
    Methode2;
  End
  Else
    Methode1;
  If a = 3 Then Begin
    Methode2;
  End
  Else Begin
    Methode1;
  End;
  Case a Of
    0: Begin
        Methode2;
      End;
    1: Methode3;
  Else Begin
      Methode1;
    End;
  End;
End;

Procedure TForm1.Button2Click(Sender: TObject);
Begin
  // Nichts ;)
End;

End.

