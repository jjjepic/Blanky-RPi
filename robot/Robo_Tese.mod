MODULE Robo_Tese

  !_____________________________________________________
  !                                                     |
  !                  MESTRADO 2025/2026                 |
  !                     Dissertação                     |
  !_____________________________________________________|
  
  
  !DEFINIÇÃO DA FERRAMENTA
  PERS tooldata toolVentosa:=[TRUE,[[0,0,215],[1,0,0,0]],[5,[85,0,85],[1,0,0,0],0.012,0.012,0.012]]; 
  
  !DEFINIÇÃO DOS PONTOS CONSTANTES
  CONST jointtarget phome:=[[0,0,0,0,0,0],[9E+9,9E+9,9E+9,9E+9,9E+9,9E+9]];
  CONST robtarget pInM:=[[1260.88,137.99,546.48],[0.0388556,0.0024815,0.999236,-0.00352299],[0,-1,0,0],[9E+09,9E+09,9E+09,9E+09,9E+09,9E+09]];
  CONST robtarget pInNM:=[[1260.88,-90.95,548.48],[0.0388541,0.00247767,0.999236,-0.00352267],[-1,-1,-1,0],[9E+09,9E+09,9E+09,9E+09,9E+09,9E+09]];
  CONST robtarget pOutM:=[[924.71,-800.58,518.90],[0.038856,0.00247461,0.999236,-0.00352212],[-1,0,-1,0],[9E+09,9E+09,9E+09,9E+09,9E+09,9E+09]];
  CONST robtarget pOutNM:=[[924.71,-600.43,518.90],[0.00569117,-0.0016947,0.999965,-0.00593552],[-1,-1,-1,0],[9E+09,9E+09,9E+09,9E+09,9E+09,9E+09]];    
    
  !DEFINIÇÃO DE PONTOS VARIÁVEIS 
  VAR robtarget pInAproxM;
  VAR robtarget pInAproxNM;
  VAR robtarget pInSaiM;
  VAR robtarget pInSaiNM;
  VAR robtarget pOutAproxM;
  VAR robtarget pOutAproxNM;
  VAR robtarget pOutSaiM;
  VAR robtarget pOutSaiNM;
  VAR robtarget pAtual;
    
  !DEFINIÇÃO DE VARIAVÉIS DE INTERRUPÇÃO
  VAR intnum iTrapM;
  VAR intnum iTrapNM;
  VAR intnum voltablue:=0;
  VAR intnum voltagreen:=0;
  VAR intnum voltared:=0;
  VAR num nFirstScan:=1;
  
  !_____________________________________________________
  !                                                     |
  !                         MAIN                        |
  !_____________________________________________________|
  
  PROC main()
    SingArea\Wrist;
    IF (nFirstScan=1 OR DI11_1=0) THEN
        MoveAbsJ pHome\NoEoffs,v1000,fine,toolVentosa;  !MOVER PARA PONTO HOME DO ROBÔ
        nFirstScan:=0;
    ENDIF

    !____________________________CHAMAR ROTINA DE INTERRUPÇÃO DO ROBÔ PARA O COMANDO ROBÔ M____________________________
    IDelete iTrapM;                     !ELIMINA/LIMPA O VALOR DA VARIÁVEL DE INTERRUPÇÃO [iTrapM]   
    CONNECT iTrapM WITH rTrapM;         !LIGA A VARIÁVEL DE INTERRUPÇÃO À ROTINA TRAP [rTrapM]
    ISignalDI DI11_6,1, iTrapM;         !QUANDO DI11_6 = 1 EM FLANCO POSITIVO, EXECUTA A ROTINA TRAP [rTrapM] 
           
    !____________________________CHAMAR ROTINA DE INTERRUPÇÃO DO ROBÔ PARA O COMANDO ROBÔ NM___________________________
    IDelete iTrapNM;                    !ELIMINA/LIMPA O VALOR DA VARIÁVEL DE INTERRUPÇÃO [iTrapNM]
    CONNECT iTrapNM WITH rTrapNM;       !LIGA A VARIÁVEL DE INTERRUPÇÃO À ROTINA TRAP [rTrapNM]
    ISignalDI DI11_7,1, iTrapNM;        !QUANDO DI11_7 = 1 EM FLANCO POSITIVO, EXECUTA A ROTINA TRAP [rTrapNM] 
  ENDPROC
  
  !_____________________________________________________
  !                                                     |
  !                       ROTINAS                       |
  !_____________________________________________________|
    
  !_____________ROTINA DE INTERRUPÇÃO PARA PEÇAS M_____________
  TRAP rTrapM
    pInAproxM:= Offs(pInM,0,0,100);       
    MoveJ pInAproxM,v200,z50,toolVentosa; 
    Waittime 0.5;                         
    MoveL pInM,v200,z50,toolVentosa;   
    Waittime 0.5;
    rFecharGripper;
    Waittime 0.5;    
    MoveL pInAproxM,v200,z50,toolVentosa;
    pInSaiM:= Offs(pInM,0,-300,100); 
    MoveL pInSaiM,v200,z50,toolVentosa;
    pOutAproxM:= Offs(pOutM,0,0,100);     
    MoveJ pOutAproxM,v200,z50,toolVentosa;
    Waittime 0.5;                        
    MoveL pOutM,v200,z50,toolVentosa;   
    Waittime 0.5;
    rAbrirGripper;
    Waittime 0.5;    
    MoveL pOutAproxM,v200,z50,toolVentosa;
    pOutSaiM:= Offs(pOutM,-300,0,100);    
    MoveL pOutSaiM,v200,z50,toolVentosa;
    MoveAbsJ pHome,v200,z50,toolVentosa;    
  ENDTRAP
    
  !_____________ROTINA DE INTERRUPÇÃO PARA PEÇAS NM____________
  TRAP rTrapNM
    pInAproxNM:= Offs(pInNM,0,0,100);       
    MoveJ pInAproxNM,v200,z50,toolVentosa; 
    Waittime 0.5;                         
    MoveL pInNM,v200,z50,toolVentosa;   
    Waittime 0.5;
    rFecharGripper;
    Waittime 0.5;    
    MoveL pInAproxNM,v200,z50,toolVentosa;
    pInSaiNM:= Offs(pInNM,0,-300,100); 
    MoveL pInSaiNM,v200,z50,toolVentosa;
    pOutAproxNM:= Offs(pOutNM,0,0,100);    
    MoveJ pOutAproxNM,v200,z50,toolVentosa;
    Waittime 0.5;                        
    MoveL pOutNM,v200,z50,toolVentosa;   
    Waittime 0.5;
    rAbrirGripper;
    Waittime 0.5;
    MoveL pOutAproxNM,v200,z50,toolVentosa;
    pOutSaiNM:= Offs(pOutNM,-300,0,100); 
    MoveL pOutSaiNM,v200,z50,toolVentosa;
    MoveAbsJ pHome,v200,z50,toolVentosa;    
  ENDTRAP 
   
  PROC rFecharGripper()
    	SetDO DO10_1,1;
    	WaitTime 0.5;
  ENDPROC

  PROC rAbrirGripper()
    	SetDO DO10_1,0;
    	WaitTime 0.5;
  ENDPROC
    
ENDMODULE