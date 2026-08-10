//+------------------------------------------------------------------+
//|                                    TradingPanel_Pro_v2_81_ADAPTIVE_TYPOGRAPHY.mq5    |
//|                     jpXCode — Commercial Trading Console          |
//|   v2.81 — ADAPTIVE TYPOGRAPHY • RESPONSIVE UI • FIXED MAXIMIZE • 4-SIDE RESIZE  |
//+------------------------------------------------------------------+
#property copyright "jpXCode — TradingPanel Pro"
#property version   "2.81"
#property description "v2.81: adaptive typography, responsive spacing, fixed maximize, real-time sync UI"
#property strict

#include <Trade\Trade.mqh>

//====================================================================
// INPUTS
//====================================================================
input group "=== PANEL ==="
input int   InpPanelX     = 20;
input int   InpPanelY     = 30;
input int   InpPanelWidth = 380;

input group "=== TRADING ==="
input bool   InpUseBE          = true;
input double InpBE_Trigger     = 10.0;
input double InpBE_Offset      = 2.0;
input bool   InpUseTrailing    = true;
input double InpTrailPips      = 10.0;
input int    InpMaxSpreadPts   = 0;

input group "=== PROTECTION ==="
input bool   InpUseTimeMgr     = false;
input int    InpStartHour      = 8;
input int    InpEndHour        = 20;
input bool   InpUseEquityProt  = false;
input double InpMaxDrawdown    = 5.0;
input double InpDailyLossLimit = 3.0;
input bool   InpBlockNewTrades = true;

input group "=== MAGIC / EXECUTION ==="
input ulong  InpMagicNumber    = 20260809;
input int    InpSlippage       = 10;

//====================================================================
// THEME
//====================================================================
enum ENUM_PANEL_THEME { THEME_MIDNIGHT=0, THEME_GRAPHITE=1, THEME_EMERALD=2 };
int  g_Theme = THEME_MIDNIGHT;
bool g_PreviousFG = false;

color gC_BG, gC_HDR, gC_SEC, gC_FIELD;
color gC_TEXT, gC_MUTED, gC_ACCENT;
color gC_BUY, gC_SELL, gC_BTN, gC_BTN2, gC_INFO, gC_WARN;
color gC_POS, gC_NEG;

void ApplyTheme()
{
   if(g_Theme==THEME_GRAPHITE){
      gC_BG=C'16,19,25'; gC_HDR=C'24,28,36'; gC_SEC=C'24,28,36'; gC_FIELD=C'13,16,22';
      gC_TEXT=C'230,236,248'; gC_MUTED=C'130,145,168'; gC_ACCENT=C'208,168,68';
      gC_BUY=C'20,138,76'; gC_SELL=C'198,52,62'; gC_BTN=C'38,44,58'; gC_BTN2=C'52,60,76';
      gC_INFO=C'48,88,138'; gC_WARN=C'158,98,18'; gC_POS=C'70,208,118'; gC_NEG=C'238,98,98';
   } else if(g_Theme==THEME_EMERALD){
      gC_BG=C'7,18,16'; gC_HDR=C'11,30,26'; gC_SEC=C'13,34,30'; gC_FIELD=C'7,22,20';
      gC_TEXT=C'228,246,242'; gC_MUTED=C'125,168,158'; gC_ACCENT=C'38,198,178';
      gC_BUY=C'18,152,68'; gC_SELL=C'208,58,68'; gC_BTN=C'18,48,44'; gC_BTN2=C'26,62,56';
      gC_INFO=C'16,108,96'; gC_WARN=C'158,98,18'; gC_POS=C'70,208,118'; gC_NEG=C'238,98,98';
   } else {
      gC_BG=C'9,16,27'; gC_HDR=C'13,22,38'; gC_SEC=C'16,28,46'; gC_FIELD=C'9,19,33';
      gC_TEXT=C'230,238,252'; gC_MUTED=C'125,145,175'; gC_ACCENT=C'54,182,245';
      gC_BUY=C'18,152,68'; gC_SELL=C'208,58,68'; gC_BTN=C'26,42,66'; gC_BTN2=C'34,52,80';
      gC_INFO=C'24,98,146'; gC_WARN=C'162,102,20'; gC_POS=C'70,208,118'; gC_NEG=C'238,98,98';
   }
}
string ThemeName(){ return g_Theme==THEME_GRAPHITE?"GRAPHITE":(g_Theme==THEME_EMERALD?"EMERALD":"MIDNIGHT"); }

CTrade trade;
string PFX = "TP81_";

//====================================================================
// PANEL GEOMETRY
//====================================================================
int g_PX, g_PY, g_PW, g_PH;   // panel rect (absolute pixels)
const int MIN_W = 280, MAX_W = 1600;
const int MIN_H = 324, MAX_H = 1600;
const int EDGE  = 8;           // resize grab zone px

bool g_Minimized  = false;
bool g_Maximized  = false;
int  g_RestoreX, g_RestoreY, g_RestoreW, g_RestoreH; // for un-maximize

// Row heights — will be recalculated on resize
int RH_HDR, RH_MKT, RH_ORD, RH_BS, RH_POS, RH_MGR, RH_ACC, RH_STAT, RH_FOOT;
const int PAD=8, GAP=4;
int BROW=26;
const int BASE_LAYOUT_H=416;

// Font scale is driven by BOTH width and height so text follows the panel
// instead of becoming tiny when the user resizes the console.
// -------------------------------------------------------------------
// ADAPTIVE TYPOGRAPHY
// -------------------------------------------------------------------
// Font scaling is deliberately softer than geometric scaling.  A panel
// can become very large, but typography must NOT grow at the same rate as
// the panel because that causes labels to collide vertically.  We therefore
// use a bounded typographic scale and let each section choose its own line
// rhythm.
double UIScale()
{
   double sw=(double)g_PW/380.0;
   double sh=(double)g_PH/(double)BASE_LAYOUT_H;
   double s=MathMin(sw,sh);
   return MathMax(0.72,MathMin(1.35,s));
}

int FontSize(int base)
{
   int z=(int)MathRound((double)base*UIScale());
   return MathMax(5,z);
}

// Safe vertical rhythm for labels.  Every repeated line now gets spacing
// derived from the actual rendered font size instead of hard-coded 14/17 px.
int TextStep(int base)
{
   return MathMax(10,FontSize(base)+5);
}

int HeaderTitleSize(){ return FontSize(9); }
int HeaderSubSize(){ return FontSize(7); }
int HeaderStatusSize(){ return FontSize(7); }

// Conservative text-fit heuristic for compact buttons. MQL5 chart objects
// do not expose reliable pixel text measurement, so reserve horizontal space
// and also leave a little vertical safety margin.
int ButtonFontSize(string t,int base,int w)
{
   int z=FontSize(base);
   int len=StringLen(t);
   if(len<=0) return z;
   double charWidth=(z<=6 ? 0.56 : 0.60);
   int fit=(int)MathFloor(((double)MathMax(14,w-12))/(len*charWidth));
   fit=MathMax(5,MathMin(z,fit));
   return fit;
}

void CalcRowHeights()
{
   if(g_Minimized){
      RH_HDR=44; RH_MKT=RH_ORD=RH_BS=RH_POS=RH_MGR=RH_ACC=RH_STAT=RH_FOOT=0;
      BROW=26;
      return;
   }

   // IMPORTANT: g_PH is the authoritative requested height.
   // The old implementation recalculated g_PH from TotalH(), which made
   // vertical resize and maximize collapse back to the reference height.
   double scale=MathMax(0.78,(double)g_PH/(double)BASE_LAYOUT_H);
   RH_HDR  =(int)MathRound(44*scale);
   RH_MKT  =(int)MathRound(58*scale);
   RH_ORD  =(int)MathRound(40*scale);
   RH_BS   =(int)MathRound(36*scale);
   RH_POS  =(int)MathRound(34*scale);
   RH_MGR  =(int)MathRound(62*scale);
   RH_ACC  =(int)MathRound(76*scale);
   RH_STAT =(int)MathRound(24*scale);
   RH_FOOT =(int)MathRound(18*scale);
   BROW    =MathMax(22,(int)MathRound(26*scale));

   // Absorb rounding error into the account section so the generated layout
   // always fills the exact panel height.
   int delta=g_PH-TotalH();
   RH_ACC=MathMax(48,RH_ACC+delta);
}

int TotalH()
{
   return RH_HDR+RH_MKT+RH_ORD+RH_BS+RH_POS+RH_MGR+RH_ACC+RH_STAT+RH_FOOT + GAP*6;
}

// Section Y absolute positions (computed after CalcRowHeights)
int SecY(int sec)
{
   int y = g_PY;
   if(sec==0) return y;  y+=RH_HDR+GAP;
   if(sec==1) return y;  y+=RH_MKT+GAP;
   if(sec==2) return y;  y+=RH_ORD+GAP;
   if(sec==3) return y;  y+=RH_BS+GAP;
   if(sec==4) return y;  y+=RH_POS+GAP;
   if(sec==5) return y;  y+=RH_MGR+GAP;
   if(sec==6) return y;  y+=RH_ACC+GAP;
   if(sec==7) return y;  y+=RH_STAT;
   if(sec==8) return y;
   return y+RH_FOOT;
}

//====================================================================
// RESIZE STATE
//====================================================================
enum ENUM_EDGE { EDGE_NONE=0, EDGE_LEFT, EDGE_RIGHT, EDGE_TOP, EDGE_BOTTOM,
                 EDGE_TL, EDGE_TR, EDGE_BL, EDGE_BR };
ENUM_EDGE g_ResizeEdge = EDGE_NONE;
int g_ResStartPX, g_ResStartPY, g_ResStartPW, g_ResStartPH;
int g_ResStartMX, g_ResStartMY;

// Drag
bool g_Dragging=false;
int  g_DragMX0,g_DragMY0,g_DragPX0,g_DragPY0;
bool g_DragHappened=false;

//====================================================================
// FEATURE STATE
//====================================================================
bool g_UseTrailing, g_UseTimeMgr, g_UseEquityProt;
bool g_ShowLines=false, g_HideSLTP=false, g_EquityLocked=false;
bool g_InfoVisible=false, g_SettingsVisible=false;

// Manual lot
bool   g_LotEditing=false;
string g_LotBuffer="";
double g_Lot=0.01, g_SLPrice=0, g_TPPrice=0;

// Sync
datetime g_LastCloseTime=0, g_DayAnchorTime=0;
double   g_DayStartBalance=0;
ulong    g_TransactionCount=0, g_SyncCount=0;
bool     g_StateDirty=true;
ulong    g_LastManageMs=0, g_LastUiMs=0, g_LastSyncMs=0;
int      g_TickSkip=0;
int      h_ATR=INVALID_HANDLE;

// Market/account
double g_Bid=0,g_Ask=0,g_SpreadPts=0;
double g_Balance=0,g_Equity=0,g_FreeMargin=0,g_MarginLevel=0;
double g_FloatingPL=0,g_AllFloatingPL=0,g_TodayClosedPL=0;
int    g_BuyCount=0,g_SellCount=0,g_PositionCount=0,g_PendingCount=0;
int    g_AllPositionCount=0,g_ManagedPositionCount=0,g_TodayDeals=0;
ulong  g_TotalTicks=0;
long   g_PingUs=-1;
string g_LastTradeEvent="STARTUP", g_SyncState="SYNCING";
bool   g_SyncHealthy=true;

//====================================================================
// LIFECYCLE
//====================================================================
int OnInit()
{
   ApplyTheme();
   trade.SetExpertMagicNumber(InpMagicNumber);
   trade.SetDeviationInPoints(InpSlippage);
   SetDynamicFilling();
   h_ATR=iATR(_Symbol,PERIOD_CURRENT,14);

   g_PX=InpPanelX; g_PY=InpPanelY;
   g_PW=MathMax(MIN_W,MathMin(MAX_W,InpPanelWidth));
   g_PH=BASE_LAYOUT_H;
   CalcRowHeights();
   g_Lot=NormalizeVolume(SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN));
   g_UseTrailing=InpUseTrailing; g_UseTimeMgr=InpUseTimeMgr; g_UseEquityProt=InpUseEquityProt;

   ResetDailyAnchor(true);
   ClampPanel();
   BuildPanel();

   g_PreviousFG=(bool)ChartGetInteger(0,CHART_FOREGROUND);
   ChartSetInteger(0,CHART_FOREGROUND,false);
   ChartSetInteger(0,CHART_EVENT_MOUSE_MOVE,true);
   ChartSetInteger(0,CHART_MOUSE_SCROLL,true);
   EventSetMillisecondTimer(250);

   RefreshState(true);
   UpdateAllUI();
   Print("[TradingPanel Pro 2.70] OK | Magic=",InpMagicNumber);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(h_ATR!=INVALID_HANDLE) IndicatorRelease(h_ATR);
   ObjectsDeleteAll(0,PFX);
   ChartSetInteger(0,CHART_FOREGROUND,g_PreviousFG);
   ChartSetInteger(0,CHART_MOUSE_SCROLL,true);
}

void OnTick()
{
   UpdateMarketSnap();
   g_TickSkip++;
   if(g_TickSkip<3){ FastUpdate(); return; }
   g_TickSkip=0;
   UpdateLiveProfit();
   ulong now=GetTickCount64();
   if(now-g_LastManageMs>=100){ g_LastManageMs=now; RunManagement(); }
}

void OnTimer()
{
   ulong now=GetTickCount64();
   UpdateMarketSnap(); UpdateLiveProfit(); RefreshState(false);
   if(now-g_LastUiMs>=250){ g_LastUiMs=now; UpdateAllUI(); }
   if(now-g_LastSyncMs>=1000||g_StateDirty){ g_LastSyncMs=now; RefreshState(true); }
}

void OnTrade(){ g_StateDirty=true; g_LastTradeEvent="TRADE"; }
void OnTradeTransaction(const MqlTradeTransaction &t,const MqlTradeRequest &r,const MqlTradeResult &res)
{ g_TransactionCount++; g_StateDirty=true; g_LastTradeEvent=EnumToString(t.type); }

//====================================================================
// STATE
//====================================================================
void RefreshState(bool auth)
{
   g_Balance=AccountInfoDouble(ACCOUNT_BALANCE);
   g_Equity=AccountInfoDouble(ACCOUNT_EQUITY);
   g_FreeMargin=AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   g_MarginLevel=AccountInfoDouble(ACCOUNT_MARGIN_LEVEL);
   g_PingUs=(long)TerminalInfoInteger(TERMINAL_PING_LAST);
   if(!auth&&!g_StateDirty) return;

   g_FloatingPL=0; g_AllFloatingPL=0;
   g_BuyCount=0; g_SellCount=0; g_PositionCount=0; g_PendingCount=0;
   g_AllPositionCount=0; g_ManagedPositionCount=0;

   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong tk=PositionGetTicket(i); if(tk==0||!PositionSelectByTicket(tk)) continue;
      string sym=PositionGetString(POSITION_SYMBOL);
      bool isMy=sym==_Symbol&&(ulong)PositionGetInteger(POSITION_MAGIC)==InpMagicNumber;
      double pl=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      g_AllPositionCount++; g_AllFloatingPL+=pl;
      if(sym==_Symbol){
         g_PositionCount++; g_FloatingPL+=pl;
         if(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY) g_BuyCount++; else g_SellCount++;
      }
      if(isMy) g_ManagedPositionCount++;
   }
   for(int i=OrdersTotal()-1;i>=0;i--){
      ulong tk=OrderGetTicket(i); if(tk==0||!OrderSelect(tk)) continue;
      if(OrderGetString(ORDER_SYMBOL)==_Symbol) g_PendingCount++;
   }
   UpdateTodayHistory();
   g_SyncState="SYNCED"; g_SyncHealthy=true; g_StateDirty=false; g_SyncCount++;
}

void UpdateTodayHistory()
{
   g_TodayDeals=0; g_TodayClosedPL=0;
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt); dt.hour=0; dt.min=0; dt.sec=0;
   if(!HistorySelect(StructToTime(dt),TimeCurrent())) return;
   int total=HistoryDealsTotal();
   for(int i=0;i<total;i++){
      ulong d=HistoryDealGetTicket(i); if(d==0) continue;
      long tp=HistoryDealGetInteger(d,DEAL_TYPE);
      if(tp!=DEAL_TYPE_BUY&&tp!=DEAL_TYPE_SELL) continue;
      g_TodayDeals++;
      long en=HistoryDealGetInteger(d,DEAL_ENTRY);
      if(en==DEAL_ENTRY_OUT||en==DEAL_ENTRY_OUT_BY||en==DEAL_ENTRY_INOUT)
         g_TodayClosedPL+=HistoryDealGetDouble(d,DEAL_PROFIT)+HistoryDealGetDouble(d,DEAL_SWAP)+HistoryDealGetDouble(d,DEAL_COMMISSION);
   }
}

void ResetDailyAnchor(bool force)
{
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt); dt.hour=0; dt.min=0; dt.sec=0;
   datetime today=StructToTime(dt);
   if(force||g_DayAnchorTime!=today){ g_DayAnchorTime=today; g_DayStartBalance=AccountInfoDouble(ACCOUNT_BALANCE); if(force) g_EquityLocked=false; }
}

void RunManagement()
{
   ResetDailyAnchor(false);
   if(InpUseBE)       ManageBreakeven();
   if(g_UseTrailing)  ManageTrailing();
   if(g_UseTimeMgr)   CheckTimeManager();
   if(g_UseEquityProt)CheckEquityProtection();
}

//====================================================================
// SAFETY / EXECUTION
//====================================================================
void SetDynamicFilling()
{
   long f=(long)SymbolInfoInteger(_Symbol,SYMBOL_FILLING_MODE);
   if((f&SYMBOL_FILLING_FOK)==SYMBOL_FILLING_FOK)      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else if((f&SYMBOL_FILLING_IOC)==SYMBOL_FILLING_IOC) trade.SetTypeFilling(ORDER_FILLING_IOC);
   else                                                  trade.SetTypeFilling(ORDER_FILLING_RETURN);
}
bool IsSpreadOK()   { return InpMaxSpreadPts<=0||g_SpreadPts<=InpMaxSpreadPts; }
bool IsTradingWin()
{
   if(!g_UseTimeMgr) return true;
   MqlDateTime dt; TimeToStruct(TimeCurrent(),dt); int h=dt.hour;
   if(InpStartHour==InpEndHour) return true;
   if(InpStartHour<InpEndHour)  return h>=InpStartHour&&h<InpEndHour;
   return h>=InpStartHour||h<InpEndHour;
}
bool CanOpen()
{
   if(g_EquityLocked)                    { SetStat("BLOCKED: EQUITY LOCK",gC_NEG); return false; }
   if(InpBlockNewTrades&&!IsTradingWin()){ SetStat("BLOCKED: TIME WINDOW",gC_WARN); return false; }
   if(!IsSpreadOK())                      { SetStat("BLOCKED: SPREAD HIGH",gC_WARN); return false; }
   return true;
}
void SetStat(string t,color c){ if(ObjExists(PFX+"L_STAT")){ ObjTxt(PFX+"L_STAT",t); ObjClr(PFX+"L_STAT",c); } }

double GetATR(){ if(h_ATR==INVALID_HANDLE) return _Point*100; double b[]; ArraySetAsSeries(b,true); if(CopyBuffer(h_ATR,0,0,1,b)>0&&b[0]>0) return b[0]; return _Point*100; }
double PipSz() { return (_Digits==3||_Digits==5)?_Point*10:_Point; }
double StopDist(){ return (double)SymbolInfoInteger(_Symbol,SYMBOL_TRADE_STOPS_LEVEL)*_Point; }

void ExecuteBuy()
{
   if(!CanOpen()) return;
   double p=g_Ask; if(p<=0) return;
   double atr=GetATR(), d=StopDist();
   double sl=g_ShowLines&&g_SLPrice>0?g_SLPrice:p-atr*1.5;
   double tp=g_ShowLines&&g_TPPrice>0?g_TPPrice:p+atr*3.0;
   if(d>0){ if(p-sl<d) sl=p-d; if(tp-p<d) tp=p+d; }
   SetStat("EXECUTING...",gC_ACCENT);
   if(trade.Buy(g_Lot,_Symbol,p,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"TPPanel"))
      SetStat("BUY OK",gC_POS);
   else SetStat("BUY FAIL "+IntegerToString((int)trade.ResultRetcode()),gC_NEG);
   g_StateDirty=true;
}
void ExecuteSell()
{
   if(!CanOpen()) return;
   double p=g_Bid; if(p<=0) return;
   double atr=GetATR(), d=StopDist();
   double sl=g_ShowLines&&g_SLPrice>0?g_SLPrice:p+atr*1.5;
   double tp=g_ShowLines&&g_TPPrice>0?g_TPPrice:p-atr*3.0;
   if(d>0){ if(sl-p<d) sl=p+d; if(p-tp<d) tp=p-d; }
   SetStat("EXECUTING...",gC_ACCENT);
   if(trade.Sell(g_Lot,_Symbol,p,NormalizeDouble(sl,_Digits),NormalizeDouble(tp,_Digits),"TPPanel"))
      SetStat("SELL OK",gC_POS);
   else SetStat("SELL FAIL "+IntegerToString((int)trade.ResultRetcode()),gC_NEG);
   g_StateDirty=true;
}

//====================================================================
// POSITION MANAGEMENT
//====================================================================
bool IsManaged(){ return PositionGetString(POSITION_SYMBOL)==_Symbol&&(ulong)PositionGetInteger(POSITION_MAGIC)==InpMagicNumber; }
void ManageBreakeven()
{
   double pip=PipSz();
   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong tk=PositionGetTicket(i); if(tk==0||!PositionSelectByTicket(tk)||!IsManaged()) continue;
      double op=PositionGetDouble(POSITION_PRICE_OPEN),sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
      bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      double pr=buy?g_Bid:g_Ask;
      if(buy&&pr>=op+InpBE_Trigger*pip&&(sl==0||sl<op)) trade.PositionModify(tk,NormalizeDouble(op+InpBE_Offset*pip,_Digits),tp);
      else if(!buy&&pr<=op-InpBE_Trigger*pip&&(sl==0||sl>op)) trade.PositionModify(tk,NormalizeDouble(op-InpBE_Offset*pip,_Digits),tp);
   }
}
void ForceBE()
{
   double pip=PipSz();
   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong tk=PositionGetTicket(i); if(tk==0||!PositionSelectByTicket(tk)||!IsManaged()) continue;
      double op=PositionGetDouble(POSITION_PRICE_OPEN),tp=PositionGetDouble(POSITION_TP);
      bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      trade.PositionModify(tk,NormalizeDouble(buy?op+InpBE_Offset*pip:op-InpBE_Offset*pip,_Digits),tp);
   }
   g_StateDirty=true; SetStat("BREAKEVEN APPLIED",gC_POS);
}
void ManageTrailing()
{
   double dist=InpTrailPips*PipSz(); if(dist<=0) return;
   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong tk=PositionGetTicket(i); if(tk==0||!PositionSelectByTicket(tk)||!IsManaged()) continue;
      double sl=PositionGetDouble(POSITION_SL),tp=PositionGetDouble(POSITION_TP);
      bool buy=PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY;
      double pr=buy?g_Bid:g_Ask;
      double nsl=NormalizeDouble(buy?pr-dist:pr+dist,_Digits);
      double md=StopDist();
      if(md>0) nsl=buy?MathMin(nsl,pr-md):MathMax(nsl,pr+md);
      if(buy&&(sl==0||nsl>sl)&&nsl<pr) trade.PositionModify(tk,nsl,tp);
      else if(!buy&&(sl==0||nsl<sl)&&nsl>pr) trade.PositionModify(tk,nsl,tp);
   }
}
void CheckTimeManager(){ if(IsTradingWin()) return; if(TimeCurrent()-g_LastCloseTime<60) return; if(g_PositionCount>0){ CloseAll(); g_LastCloseTime=TimeCurrent(); SetStat("TIME MANAGER: CLOSED",gC_WARN); } }
void CheckEquityProtection()
{
   if(g_DayStartBalance<=0) return;
   double dl=(g_DayStartBalance-g_Equity)/g_DayStartBalance*100;
   double dd=(g_Balance-g_Equity)/MathMax(g_Balance,0.01)*100;
   if(((InpDailyLossLimit>0&&dl>=InpDailyLossLimit)||(InpMaxDrawdown>0&&dd>=InpMaxDrawdown))&&!g_EquityLocked){
      g_EquityLocked=true; CloseAll();
      SetStat("PROTECTION LOCK",gC_NEG); Alert("TradingPanel Pro: Protection lock triggered");
   }
}

//====================================================================
// CLOSE / LOT
//====================================================================
void CloseAll()   { for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(t&&PositionSelectByTicket(t)&&IsManaged()) trade.PositionClose(t); } g_StateDirty=true; }
void CloseProfit(){ for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(t&&PositionSelectByTicket(t)&&IsManaged()&&PositionGetDouble(POSITION_PROFIT)>0) trade.PositionClose(t); } g_StateDirty=true; }
void CloseLoss()  { for(int i=PositionsTotal()-1;i>=0;i--){ ulong t=PositionGetTicket(i); if(t&&PositionSelectByTicket(t)&&IsManaged()&&PositionGetDouble(POSITION_PROFIT)<0) trade.PositionClose(t); } g_StateDirty=true; }
void PartialClose(double pct)
{
   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong t=PositionGetTicket(i); if(!t||!PositionSelectByTicket(t)||!IsManaged()) continue;
      double vol=PositionGetDouble(POSITION_VOLUME);
      double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN), st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
      double cl=NormalizeVolume(MathFloor((vol*pct/100)/st)*st);
      if(cl>=mn&&cl<vol) trade.PositionClosePartial(t,cl);
   }
   g_StateDirty=true;
}
double NormalizeVolume(double v)
{
   double mn=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MIN),mx=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_MAX),st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP);
   if(st<=0) st=mn>0?mn:0.01;
   v=MathMax(mn,MathMin(mx,MathFloor(v/st+1e-8)*st));
   int d=2; if(st>=1) d=0; else if(st>=0.1) d=1;
   return NormalizeDouble(v,d);
}
void AdjustLot(int dir){ double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP); if(st<=0) st=0.01; g_Lot=NormalizeVolume(g_Lot+dir*st); RefreshLotBtn(); }
int VolDig(){ double st=SymbolInfoDouble(_Symbol,SYMBOL_VOLUME_STEP); if(st>=1) return 0; if(st>=0.1) return 1; if(st>=0.01) return 2; return 3; }

void UpdateMarketSnap()
{
   MqlTick tick;
   if(SymbolInfoTick(_Symbol,tick)){ g_Bid=tick.bid; g_Ask=tick.ask; g_TotalTicks++; }
   else{ g_Bid=SymbolInfoDouble(_Symbol,SYMBOL_BID); g_Ask=SymbolInfoDouble(_Symbol,SYMBOL_ASK); }
   g_SpreadPts=(g_Ask-g_Bid)/MathMax(_Point,1e-10);
}
void UpdateLiveProfit()
{
   double mg=0,all=0;
   for(int i=PositionsTotal()-1;i>=0;i--){
      ulong tk=PositionGetTicket(i); if(!tk||!PositionSelectByTicket(tk)) continue;
      double pl=PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP);
      all+=pl;
      if(PositionGetString(POSITION_SYMBOL)==_Symbol&&(ulong)PositionGetInteger(POSITION_MAGIC)==InpMagicNumber) mg+=pl;
   }
   g_FloatingPL=mg; g_AllFloatingPL=all;
}

//====================================================================
// MANUAL LOT INPUT
//====================================================================
void RefreshLotBtn()
{
   string t=g_LotEditing?"► "+g_LotBuffer+"_":StringFormat("LOT  %.*f",VolDig(),g_Lot);
   ObjTxt(PFX+"B_LOT",t);
}
void StartLotEdit(){ g_LotEditing=true; g_LotBuffer=DoubleToString(g_Lot,VolDig()); ObjClr(PFX+"B_LOT",gC_ACCENT); RefreshLotBtn(); SetStat("TYPE LOT → ENTER confirm  ESC cancel",gC_ACCENT); }
void CommitLotEdit(){ double v=StringToDouble(g_LotBuffer); if(v>0) g_Lot=NormalizeVolume(v); g_LotEditing=false; g_LotBuffer=""; ObjClr(PFX+"B_LOT",gC_TEXT); RefreshLotBtn(); SetStat("LOT = "+DoubleToString(g_Lot,VolDig()),gC_POS); }
void CancelLotEdit(){ g_LotEditing=false; g_LotBuffer=""; ObjClr(PFX+"B_LOT",gC_TEXT); RefreshLotBtn(); SetStat("CANCELLED",gC_MUTED); }
void AppendLot(string ch){ if((ch>="0"&&ch<="9")||(ch=="."&&StringFind(g_LotBuffer,".")<0)) g_LotBuffer+=ch; RefreshLotBtn(); }
void BackspaceLot(){ int l=StringLen(g_LotBuffer); if(l>0) g_LotBuffer=StringSubstr(g_LotBuffer,0,l-1); RefreshLotBtn(); }

//====================================================================
// MINIMIZE / MAXIMIZE
//====================================================================
void ToggleMinimize()
{
   if(g_Maximized) ToggleMaximize(); // restore first
   if(!g_Minimized) g_RestoreH=g_PH;
   g_Minimized=!g_Minimized;
   if(g_Minimized){
      g_InfoVisible=false; g_SettingsVisible=false;
      g_PH=RH_HDR>0?RH_HDR:44;
   } else {
      g_PH=MathMax(MIN_H,g_RestoreH>0?g_RestoreH:BASE_LAYOUT_H);
   }
   CalcRowHeights();
   BuildPanel(); UpdateAllUI();
}
void ToggleMaximize()
{
   int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   int ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   if(cw<=0) cw=900;
   if(ch<=0) ch=650;

   if(!g_Maximized){
      g_RestoreX=g_PX; g_RestoreY=g_PY; g_RestoreW=g_PW; g_RestoreH=g_PH;
      g_PX=0; g_PY=0; g_PW=cw; g_PH=ch;
      g_Maximized=true; g_Minimized=false;
   } else {
      g_PX=g_RestoreX; g_PY=g_RestoreY;
      g_PW=g_RestoreW; g_PH=MathMax(MIN_H,g_RestoreH);
      g_Maximized=false;
   }
   ClampPanel();
   CalcRowHeights();
   BuildPanel(); UpdateAllUI();
}

//====================================================================
// UI UPDATE
//====================================================================
void FastUpdate()
{
   if(g_Minimized||!ObjExists(PFX+"L_BID")) return;
   ObjTxt(PFX+"L_BID",DoubleToString(g_Bid,_Digits));
   ObjTxt(PFX+"L_ASK",DoubleToString(g_Ask,_Digits));
   ChartRedraw(0);
}
void UpdateAllUI()
{
   if(!ObjExists(PFX+"BG")) return;
   if(g_Minimized){ UIMini(); ChartRedraw(0); return; }
   UIMarket(); UIAccount(); UIStatus(); UIToggles();
   if(!g_LotEditing) RefreshLotBtn();
   // Update header buttons text
   ObjTxt(PFX+"B_MINI", g_Minimized?"▲":"▼");
   ObjTxt(PFX+"B_MAXM", g_Maximized?"❐":"□");
   ChartRedraw(0);
}
void UIMini()
{
   bool conn=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   ObjTxt(PFX+"L_MINLIVE",conn?"● LIVE":"● OFFLINE"); ObjClr(PFX+"L_MINLIVE",conn?gC_POS:gC_NEG);
}
void UIMarket()
{
   ObjTxt(PFX+"L_BID",DoubleToString(g_Bid,_Digits));
   ObjTxt(PFX+"L_ASK",DoubleToString(g_Ask,_Digits));
   ObjTxt(PFX+"L_SPR",StringFormat("SPR %.0f pts",g_SpreadPts)); ObjClr(PFX+"L_SPR",IsSpreadOK()?gC_MUTED:gC_WARN);
   ObjTxt(PFX+"L_TICK",TimeToString(TimeCurrent(),TIME_SECONDS));
}
void UIAccount()
{
   string cu=AccountInfoString(ACCOUNT_CURRENCY);
   ObjTxt(PFX+"L_BAL", StringFormat("BAL  %s %.2f",cu,g_Balance));
   ObjTxt(PFX+"L_EQT", StringFormat("EQ   %s %.2f",cu,g_Equity)); ObjClr(PFX+"L_EQT",g_Equity>=g_Balance?gC_POS:gC_NEG);
   ObjTxt(PFX+"L_FREE",StringFormat("FREE %.2f",g_FreeMargin));
   ObjTxt(PFX+"L_PL",  StringFormat("P/L  %+.2f",g_FloatingPL));   ObjClr(PFX+"L_PL",g_FloatingPL>=0?gC_POS:gC_NEG);
   ObjTxt(PFX+"L_POS", StringFormat("POS %d  BUY %d  SELL %d  PEND %d",g_PositionCount,g_BuyCount,g_SellCount,g_PendingCount));
   ObjTxt(PFX+"L_MGR", StringFormat("MGR %d  DEALS %d  CLOSED %+.2f",g_ManagedPositionCount,g_TodayDeals,g_TodayClosedPL));
   ObjTxt(PFX+"L_MARG",g_MarginLevel>0?StringFormat("MARGIN %.1f%%",g_MarginLevel):"MARGIN --");
}
void UIStatus()
{
   bool conn=(bool)TerminalInfoInteger(TERMINAL_CONNECTED);
   ObjTxt(PFX+"L_LIVE",conn?"● LIVE":"● OFFLINE"); ObjClr(PFX+"L_LIVE",conn?gC_POS:gC_NEG);
   string md=g_EquityLocked?"LOCKED":(IsTradingWin()?"READY":"TIME OFF");
   ObjTxt(PFX+"L_READY",md); ObjClr(PFX+"L_READY",g_EquityLocked?gC_NEG:(IsTradingWin()?gC_POS:gC_WARN));
   if(conn&&g_SyncHealthy) SetStat(g_LastTradeEvent=="STARTUP"?"SYNCED":g_LastTradeEvent,gC_POS);
   else if(!conn) SetStat("OFFLINE",gC_NEG);
   ObjTxt(PFX+"L_SYNC",g_PingUs>=0?StringFormat("SYNC %llu | %dms",g_SyncCount,(int)(g_PingUs/1000)):StringFormat("SYNC %llu",g_SyncCount));
}
void UIToggles()
{
   ObjBG(PFX+"B_TRON", g_UseTrailing?C'16,88,56':gC_BTN);
   ObjBG(PFX+"B_TROFF",!g_UseTrailing?C'108,38,48':gC_BTN);
   ObjBG(PFX+"B_TMON", g_UseTimeMgr?C'16,88,56':gC_BTN);
   ObjBG(PFX+"B_TMOFF",!g_UseTimeMgr?C'108,38,48':gC_BTN);
   ObjBG(PFX+"B_EQON", g_UseEquityProt?C'16,88,56':gC_BTN);
   ObjBG(PFX+"B_EQOFF",!g_UseEquityProt?C'108,38,48':gC_BTN);
}

//====================================================================
// BUILD PANEL
//====================================================================
void BuildPanel()
{
   ObjectsDeleteAll(0,PFX);
   ClampPanel();
   ApplyTheme();
   CalcRowHeights();

   int x=g_PX, y=g_PY, w=g_PW;
   int iX=x+PAD, iW=w-PAD*2;

   // Main BG — no border
   Rect(PFX+"BG",x,y,w,g_PH,gC_BG,gC_BG);

   // ── RESIZE HANDLES (4 sides + 4 corners) — only when not maximized ──
   if(!g_Maximized&&!g_Minimized){
      // Left
      Rect(PFX+"RS_L",x,y+EDGE,EDGE,g_PH-EDGE*2,gC_BG,gC_BG);
      // Right
      Rect(PFX+"RS_R",x+w-EDGE,y+EDGE,EDGE,g_PH-EDGE*2,C'20,55,90',C'54,180,245');
      // Top
      Rect(PFX+"RS_T",x+EDGE,y,w-EDGE*2,EDGE,gC_BG,gC_BG);
      // Bottom
      Rect(PFX+"RS_B",x+EDGE,y+g_PH-EDGE,w-EDGE*2,EDGE,C'20,55,90',C'20,55,90');
      // Corners (visible accent on BR only for hint)
      Rect(PFX+"RS_TL",x,y,EDGE,EDGE,gC_BG,gC_BG);
      Rect(PFX+"RS_TR",x+w-EDGE,y,EDGE,EDGE,gC_BG,gC_BG);
      Rect(PFX+"RS_BL",x,y+g_PH-EDGE,EDGE,EDGE,gC_BG,gC_BG);
      Rect(PFX+"RS_BR",x+w-EDGE,y+g_PH-EDGE,EDGE,EDGE,C'54,180,245',C'54,180,245');
   }

   // ── HEADER ────────────────────────────────────────────────────────
   int hy=SecY(0);
   Rect(PFX+"HDR",x,hy,w,RH_HDR,gC_HDR,gC_HDR);
   int hTitle=HeaderTitleSize();
   int hSub=HeaderSubSize();
   int hLive=HeaderStatusSize();
   int titleY=hy+MathMax(4,(RH_HDR-hTitle-hSub-7)/2);
   int subY=titleY+hTitle+3;
   Lbl(PFX+"L_BRAND","TRADINGPANEL PRO",iX,titleY,gC_TEXT,9,"Segoe UI Semibold");
   Lbl(PFX+"L_SUB",_Symbol+"  "+EnumToString((ENUM_TIMEFRAMES)_Period),iX,subY,gC_MUTED,7);
   int statusX=iX+MathMax(132,(iW/2));
   int liveY=hy+MathMax(4,(RH_HDR-hLive-6)/2);
   Lbl(PFX+"L_LIVE","● LIVE",statusX,liveY,gC_POS,7,"Segoe UI Semibold");
   Lbl(PFX+"L_READY","READY",statusX,liveY+hLive+3,gC_POS,6);

   // Header buttons right-aligned: X, ⚙, ℹ, □(max), ▼(min)
   int bx=x+w-PAD;
   Btn(PFX+"B_CLOSE","✕", bx-24,hy+9,22,24,gC_SELL);    bx-=26;
   Btn(PFX+"B_SETTINGS","⚙",bx-22,hy+9,22,24,gC_BTN);   bx-=26;
   Btn(PFX+"B_INFO","ℹ",  bx-22,hy+9,22,24,gC_INFO);    bx-=26;
   Btn(PFX+"B_MAXM","□",  bx-22,hy+9,22,24,gC_BTN2);    bx-=26;
   Btn(PFX+"B_MINI","▼",  bx-22,hy+9,22,24,gC_BTN2);

   if(g_Minimized){
      Lbl(PFX+"L_MINLIVE","● LIVE",iX+MathMax(120,iW-80),hy+MathMax(8,(RH_HDR-FontSize(7))/2),gC_POS,7,"Segoe UI Semibold");
      ChartRedraw(0); return;
   }

   // ── TAB PAGES ─────────────────────────────────────────────────────
   if(g_InfoVisible||g_SettingsVisible){
      int ty=SecY(1), th=SecY(7)-SecY(1)-GAP;
      Rect(PFX+"TAB",iX,ty,iW,th,gC_SEC,gC_SEC);
      int lx=iX+EDGE, rX=iX+EDGE+90, ly=ty+8;

      if(g_InfoVisible){
         Lbl(PFX+"TT","LIVE INFORMATION",lx,ly,gC_ACCENT,8,"Segoe UI Semibold"); ly+=TextStep(8)+2;
         string K[]={"SYMBOL","MAGIC","POSITIONS","BUY/SELL","TERMINAL","BROKER","CONNECT","BUILD","GLOBAL","SYNC","PING","TODAY"};
         string V[12];
         V[0]=_Symbol+"  "+EnumToString((ENUM_TIMEFRAMES)_Period);
         V[1]=(string)InpMagicNumber;
         V[2]=(string)g_PositionCount+" pos  PEND "+(string)g_PendingCount;
         V[3]=(string)g_BuyCount+" / "+(string)g_SellCount;
         V[4]=TerminalInfoString(TERMINAL_NAME);
         V[5]=AccountInfoString(ACCOUNT_COMPANY);
         V[6]=(bool)TerminalInfoInteger(TERMINAL_CONNECTED)?"CONNECTED":"OFFLINE";
         V[7]="v2.81";
         V[8]=StringFormat("ALL %d  MGR %d",g_AllPositionCount,g_ManagedPositionCount);
         V[9]=StringFormat("%s  %llu cyc  %llu tx",g_SyncState,g_SyncCount,g_TransactionCount);
         V[10]=g_PingUs>=0?StringFormat("%d ms  TICKS %llu",(int)(g_PingUs/1000),g_TotalTicks):"--";
         V[11]=StringFormat("DEALS %d  CLOSED %+.2f",g_TodayDeals,g_TodayClosedPL);
         for(int i=0;i<12;i++){
            Lbl(PFX+"TK"+IntegerToString(i),K[i],lx,ly,gC_MUTED,7,"Consolas");
            Lbl(PFX+"TV"+IntegerToString(i),V[i],rX,ly,gC_TEXT,7,"Consolas");
            ly+=TextStep(7);
         }
         ly+=MathMax(3,TextStep(7)/3);
         Rect(PFX+"TSNAP",lx,ly,iW-EDGE*2,46,gC_FIELD,gC_FIELD);
         int ss=TextStep(7);
         Lbl(PFX+"TS0","ACCOUNT SNAPSHOT",lx+6,ly+4,gC_ACCENT,6,"Segoe UI Semibold");
         Lbl(PFX+"TS1",StringFormat("Balance %.2f    Equity %.2f",g_Balance,g_Equity),lx+6,ly+4+ss,gC_TEXT,7,"Consolas");
         Lbl(PFX+"TS2",StringFormat("Float P/L %+.2f    Margin %s",g_FloatingPL,g_MarginLevel>0?StringFormat("%.1f%%",g_MarginLevel):"--"),lx+6,ly+4+ss*2,gC_MUTED,7,"Consolas");
      } else {
         Lbl(PFX+"TT","CONFIGURATION",lx,ly,gC_ACCENT,8,"Segoe UI Semibold"); ly+=TextStep(8)+2;
         string K[]={"BREAKEVEN","BE TRIG","TRAILING","TIMEMGR","EQ GUARD","MAX SPR","EXEC","MAGIC"};
         string V[8];
         V[0]=InpUseBE?"ON":"OFF"; V[1]=StringFormat("%.1f pip OFF %.1f",InpBE_Trigger,InpBE_Offset);
         V[2]=StringFormat("%s  %.1f pip",g_UseTrailing?"ON":"OFF",InpTrailPips);
         V[3]=StringFormat("%s  %02d-%02d",g_UseTimeMgr?"ON":"OFF",InpStartHour,InpEndHour);
         V[4]=StringFormat("%s  DD%.1f%% D%.1f%%",g_UseEquityProt?"ON":"OFF",InpMaxDrawdown,InpDailyLossLimit);
         V[5]=InpMaxSpreadPts>0?(string)InpMaxSpreadPts+" pts":"OFF";
         V[6]="Dyn fill  Slip "+(string)InpSlippage;
         V[7]=(string)InpMagicNumber;
         for(int i=0;i<8;i++){
            Lbl(PFX+"CK"+IntegerToString(i),K[i],lx,ly,gC_MUTED,7,"Consolas");
            Lbl(PFX+"CV"+IntegerToString(i),V[i],rX,ly,gC_TEXT,7,"Consolas");
            ly+=TextStep(7);
         }
         ly+=MathMax(4,TextStep(7)/2);
         Lbl(PFX+"CTH","THEME",lx,ly,gC_MUTED,7,"Segoe UI Semibold"); ly+=TextStep(7);
         int tw=(iW-EDGE*2-GAP*2)/3;
         Btn(PFX+"B_TH1","MIDNIGHT",lx,       ly,tw,22,g_Theme==THEME_MIDNIGHT?gC_ACCENT:C'26,98,146');
         Btn(PFX+"B_TH2","GRAPHITE",lx+tw+GAP,ly,tw,22,g_Theme==THEME_GRAPHITE?gC_ACCENT:C'62,90,128');
         Btn(PFX+"B_TH3","EMERALD", lx+tw*2+GAP*2,ly,tw,22,g_Theme==THEME_EMERALD?gC_ACCENT:C'14,104,92');
      }
      BuildStatusRow(iX,iW);
      BuildFooter(iX,iW);
      ChartRedraw(0); return;
   }

   // ── MARKET ────────────────────────────────────────────────────────
   {
      int sy=SecY(1), sh=RH_MKT;
      Rect(PFX+"S_MKT",x,sy,w,sh,gC_SEC,gC_SEC);
      int hw=(iW-GAP)/2;
      // BID
      Rect(PFX+"BOX_BID",iX,sy+8,hw,sh-14,gC_FIELD,gC_FIELD);
      int mh=FontSize(10);
      int ml=FontSize(6);
      int mTop=sy+MathMax(10,(sh-ml-mh-8)/2);
      Lbl(PFX+"L_BIDC","BID",iX+6,mTop,gC_MUTED,6,"Segoe UI Semibold");
      Lbl(PFX+"L_BID","0.00000",iX+6,mTop+ml+2,gC_NEG,10,"Consolas");
      // ASK
      Rect(PFX+"BOX_ASK",iX+hw+GAP,sy+8,hw,sh-14,gC_FIELD,gC_FIELD);
      Lbl(PFX+"L_ASKC","ASK",iX+hw+GAP+6,mTop,gC_MUTED,6,"Segoe UI Semibold");
      Lbl(PFX+"L_ASK","0.00000",iX+hw+GAP+6,mTop+ml+2,gC_POS,10,"Consolas");
      // small labels
      int micro=FontSize(6);
      Lbl(PFX+"L_TICK",TimeToString(TimeCurrent(),TIME_SECONDS),iX,sy+3,gC_MUTED,6);
      Lbl(PFX+"L_SPR","SPR 0 pts",iX+iW-70,sy+3,gC_MUTED,6);
   }

   // ── ORDER SETUP ───────────────────────────────────────────────────
   {
      int sy=SecY(2), sh=RH_ORD;
      // no section bg — blends into BG
      int by=sy+(sh-BROW)/2;
      Btn(PFX+"B_LOT",StringFormat("LOT  %.*f",VolDig(),g_Lot),iX,by,82,BROW,gC_FIELD,gC_TEXT);
      ObjectSetInteger(0,PFX+"B_LOT",OBJPROP_BORDER_COLOR,gC_BTN2);
      Btn(PFX+"B_MINUS","−",iX+86,by,24,BROW,gC_BTN);
      Btn(PFX+"B_PLUS", "+",iX+114,by,24,BROW,gC_BTN);
      Btn(PFX+"B_LINES","LINES OFF",iX+146,by,76,BROW,gC_BTN2);
      int rx=iX+226;
      Btn(PFX+"B_HIDETP","SL/TP",rx,by,iW-(rx-iX),BROW,gC_BTN);
   }

   // ── BUY / SELL ────────────────────────────────────────────────────
   {
      int sy=SecY(3), sh=RH_BS;
      int hw=(iW-GAP)/2;
      Btn(PFX+"T_BUY", "BUY",  iX,       sy,hw,sh,gC_BUY);
      Btn(PFX+"T_SELL","SELL", iX+hw+GAP,sy,hw,sh,gC_SELL);
   }

   // ── POSITION ACTIONS ─────────────────────────────────────────────
   {
      int sy=SecY(4), sh=RH_POS;
      int pb=(iW-GAP*3)/4;
      Btn(PFX+"B_CAL","CLOSE ALL",iX,            sy,pb,sh,gC_SELL);
      Btn(PFX+"B_CPR","PROFIT",   iX+pb+GAP,     sy,pb,sh,C'16,88,56');
      Btn(PFX+"B_CLO","LOSS",     iX+(pb+GAP)*2, sy,pb,sh,gC_WARN);
      Btn(PFX+"B_CP5","50%",      iX+(pb+GAP)*3, sy,pb,sh,gC_BTN);
   }

   // ── RISK MANAGEMENT ──────────────────────────────────────────────
   {
      int sy=SecY(5), sh=RH_MGR;
      int rb=(iW-GAP*4)/5;
      int r1=sy+2, r2=sy+BROW+GAP+2;
      Btn(PFX+"B_BE",  "B/E",     iX,            r1,rb,BROW,gC_INFO);
      Btn(PFX+"B_TRON","TRAIL ON",iX+(rb+GAP),   r1,rb,BROW,gC_BTN);
      Btn(PFX+"B_TROFF","TRL OFF", iX+(rb+GAP)*2, r1,rb,BROW,gC_BTN);
      Btn(PFX+"B_TMON","TIME ON", iX+(rb+GAP)*3, r1,rb,BROW,gC_BTN);
      Btn(PFX+"B_TMOFF","TM OFF",  iX+(rb+GAP)*4, r1,rb,BROW,gC_BTN);
      Btn(PFX+"B_EQON","EQ ON",   iX,            r2,rb,BROW,gC_BTN);
      Btn(PFX+"B_EQOFF","EQ OFF",  iX+(rb+GAP),   r2,rb,BROW,gC_BTN);
      Btn(PFX+"B_EQR","RESET",    iX+(rb+GAP)*2, r2,rb,BROW,gC_INFO);
      int amY=r2+MathMax(4,(BROW-FontSize(6))/2);
      Lbl(PFX+"L_AM","AUTO MANAGEMENT",iX+(rb+GAP)*3,amY,gC_MUTED,6);
   }

   // ── ACCOUNT ───────────────────────────────────────────────────────
   {
      int sy=SecY(6), sh=RH_ACC;
      Rect(PFX+"S_ACC",x,sy,w,sh,gC_SEC,gC_SEC);
      int col=iW/2;
      int aStep=TextStep(7);
      int aMicro=TextStep(6);
      int aTop=sy+MathMax(6,(sh-aStep*2-aMicro*2)/2);
      Lbl(PFX+"L_BAL", "BAL  --",iX+EDGE,aTop,gC_TEXT,7,"Consolas");
      Lbl(PFX+"L_EQT", "EQ   --",iX+EDGE,aTop+aStep,gC_POS,7,"Consolas");
      Lbl(PFX+"L_FREE","FREE --",iX+EDGE+col,aTop,gC_MUTED,7,"Consolas");
      Lbl(PFX+"L_PL",  "P/L  +0.00",iX+EDGE+col,aTop+aStep,gC_POS,7,"Consolas");
      Lbl(PFX+"L_POS", "POS 0  BUY 0  SELL 0  PEND 0",iX+EDGE,aTop+aStep*2+2,gC_MUTED,6,"Consolas");
      Lbl(PFX+"L_MGR", "MGR 0  DEALS 0  CLOSED +0.00",iX+EDGE,aTop+aStep*2+2+aMicro,gC_ACCENT,6,"Consolas");
      Lbl(PFX+"L_MARG","MARGIN --",iX+EDGE,aTop+aStep*2+2+aMicro*2,gC_MUTED,6);
   }

   // ── STATUS / FOOTER ───────────────────────────────────────────────
   BuildStatusRow(iX,iW);
   BuildFooter(iX,iW);
   UIToggles();
   ChartRedraw(0);
}

void BuildStatusRow(int iX,int iW)
{
   int sy=SecY(7);
   Rect(PFX+"S_STAT",g_PX,sy,g_PW,RH_STAT,gC_FIELD,gC_FIELD);
   int fs=FontSize(6);
   int fy=sy+MathMax(3,(RH_STAT-fs)/2);
   Lbl(PFX+"L_STAT","SYNCING...",iX,fy,gC_ACCENT,6,"Segoe UI Semibold");
   Lbl(PFX+"L_SYNC","SYNC 0",iX+iW-80,fy,gC_MUTED,6);
}
void BuildFooter(int iX,int iW)
{
   int sy=SecY(8);
   Rect(PFX+"S_FOOT",g_PX,sy,g_PW,RH_FOOT,gC_BG,gC_BG);
   int fs=FontSize(6);
   Lbl(PFX+"L_AUTH","jpXCode — TradingPanel Pro v2.81",iX,sy+MathMax(2,(RH_FOOT-fs)/2),gC_MUTED,6);
}

//====================================================================
// RESIZE & DRAG LOGIC
//====================================================================
void ClampPanel()
{
   int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   int ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   if(cw<=0) cw=900; if(ch<=0) ch=650;
   g_PW=MathMax(MIN_W,MathMin(MAX_W,g_PW));
   g_PX=MathMax(0,MathMin(g_PX,MathMax(0,cw-g_PW)));
   g_PY=MathMax(0,MathMin(g_PY,MathMax(0,ch-g_PH)));
}

ENUM_EDGE DetectEdge(int mx,int my)
{
   if(mx<g_PX-2||mx>g_PX+g_PW+2||my<g_PY-2||my>g_PY+g_PH+2) return EDGE_NONE;
   bool L=mx<=g_PX+EDGE, R=mx>=g_PX+g_PW-EDGE;
   bool T=my<=g_PY+EDGE, B=my>=g_PY+g_PH-EDGE;
   if(L&&T) return EDGE_TL; if(R&&T) return EDGE_TR;
   if(L&&B) return EDGE_BL; if(R&&B) return EDGE_BR;
   if(L)    return EDGE_LEFT;  if(R) return EDGE_RIGHT;
   if(T)    return EDGE_TOP;   if(B) return EDGE_BOTTOM;
   return EDGE_NONE;
}

bool IsOnButton(int mx,int my)
{
   for(int i=ObjectsTotal(0)-1;i>=0;i--){
      string n=ObjectName(0,i);
      if(StringFind(n,PFX+"B_")!=0&&StringFind(n,PFX+"T_")!=0) continue;
      int ox=(int)ObjectGetInteger(0,n,OBJPROP_XDISTANCE), oy=(int)ObjectGetInteger(0,n,OBJPROP_YDISTANCE);
      int ow=(int)ObjectGetInteger(0,n,OBJPROP_XSIZE),     oh=(int)ObjectGetInteger(0,n,OBJPROP_YSIZE);
      if(mx>=ox&&mx<=ox+ow&&my>=oy&&my<=oy+oh) return true;
   }
   return false;
}

void ApplyResize(int mx,int my)
{
   int dx=mx-g_ResStartMX, dy=my-g_ResStartMY;
   int nx=g_ResStartPX, ny=g_ResStartPY, nw=g_ResStartPW, nh=g_ResStartPH;

   if(g_ResizeEdge==EDGE_RIGHT ||g_ResizeEdge==EDGE_TR||g_ResizeEdge==EDGE_BR) nw+=dx;
   if(g_ResizeEdge==EDGE_LEFT  ||g_ResizeEdge==EDGE_TL||g_ResizeEdge==EDGE_BL){ nx+=dx; nw-=dx; }
   if(g_ResizeEdge==EDGE_BOTTOM||g_ResizeEdge==EDGE_BL||g_ResizeEdge==EDGE_BR) nh+=dy;
   if(g_ResizeEdge==EDGE_TOP   ||g_ResizeEdge==EDGE_TL||g_ResizeEdge==EDGE_TR){ ny+=dy; nh-=dy; }

   nw=MathMax(MIN_W,MathMin(MAX_W,nw));
   int minH=g_Minimized?44:MIN_H;
   nh=MathMax(minH,MathMin(MAX_H,nh));

   if(nw!=g_PW||nh!=g_PH||nx!=g_PX||ny!=g_PY){
      g_PX=nx; g_PY=ny; g_PW=nw;
      if(!g_Minimized) g_PH=nh;
      ClampPanel();
      CalcRowHeights();
      BuildPanel(); UpdateAllUI();
   }
}

void MovePanel(int dx,int dy)
{
   if(dx==0&&dy==0) return;
   for(int i=ObjectsTotal(0)-1;i>=0;i--){
      string n=ObjectName(0,i); if(StringFind(n,PFX)!=0) continue;
      ObjectSetInteger(0,n,OBJPROP_XDISTANCE,(int)ObjectGetInteger(0,n,OBJPROP_XDISTANCE)+dx);
      ObjectSetInteger(0,n,OBJPROP_YDISTANCE,(int)ObjectGetInteger(0,n,OBJPROP_YDISTANCE)+dy);
   }
   ChartRedraw(0);
}

void OnChartEvent(const int id,const long &lparam,const double &dparam,const string &sparam)
{
   if(id==CHARTEVENT_CHART_CHANGE){
      if(h_ATR!=INVALID_HANDLE){ IndicatorRelease(h_ATR); h_ATR=INVALID_HANDLE; }
      h_ATR=iATR(_Symbol,PERIOD_CURRENT,14);
      SetDynamicFilling(); g_StateDirty=true;
      ObjTxt(PFX+"L_SUB",_Symbol+"  "+EnumToString((ENUM_TIMEFRAMES)_Period));
      if(g_Maximized){
         // Never toggle out of maximize on chart resize. Re-snap to the
         // current chart dimensions instead.
         int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
         int ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
         if(cw>0) g_PW=cw;
         if(ch>0) g_PH=ch;
         g_PX=0; g_PY=0;
         CalcRowHeights();
         BuildPanel(); UpdateAllUI();
         return;
      }
      int ox=g_PX,oy=g_PY; ClampPanel(); MovePanel(g_PX-ox,g_PY-oy);
      return;
   }

   // Keyboard: lot input
   if(id==CHARTEVENT_KEYDOWN&&g_LotEditing){
      long k=lparam;
      if(k==13||k==108)               { CommitLotEdit(); return; }
      if(k==27)                        { CancelLotEdit(); return; }
      if(k==8)                         { BackspaceLot(); return; }
      if(k>=48&&k<=57)                { AppendLot(IntegerToString((int)(k-48))); return; }
      if(k>=96&&k<=105)               { AppendLot(IntegerToString((int)(k-96))); return; }
      if(k==110||k==190||k==188)      { AppendLot("."); return; }
      return;
   }

   if(id==CHARTEVENT_MOUSE_MOVE){
      int mx=(int)lparam, my=(int)dparam;
      bool ld=((int)StringToInteger(sparam)&1)!=0;

      // ── Resize active ────────────────────────────────────────────
      if(g_ResizeEdge!=EDGE_NONE){
         if(ld){ ApplyResize(mx,my); return; }
         else  { g_ResizeEdge=EDGE_NONE; ChartSetInteger(0,CHART_MOUSE_SCROLL,true); return; }
      }

      // ── Start resize ─────────────────────────────────────────────
      if(!g_Dragging&&!g_Maximized){
         ENUM_EDGE edge=DetectEdge(mx,my);
         if(edge!=EDGE_NONE&&ld){
            g_ResizeEdge=edge;
            g_ResStartMX=mx; g_ResStartMY=my;
            g_ResStartPX=g_PX; g_ResStartPY=g_PY;
            g_ResStartPW=g_PW; g_ResStartPH=g_PH;
            ChartSetInteger(0,CHART_MOUSE_SCROLL,false);
            return;
         }
      }

      // ── Drag ─────────────────────────────────────────────────────
      bool inPanel=mx>=g_PX&&mx<=g_PX+g_PW&&my>=g_PY&&my<=g_PY+g_PH;
      if(ld&&!g_Dragging&&!g_Maximized&&inPanel&&!IsOnButton(mx,my)&&DetectEdge(mx,my)==EDGE_NONE){
         g_Dragging=true; g_DragMX0=mx; g_DragMY0=my; g_DragPX0=g_PX; g_DragPY0=g_PY; g_DragHappened=false;
         ChartSetInteger(0,CHART_MOUSE_SCROLL,false);
      } else if(ld&&g_Dragging){
         int cw=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS), ch=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
         int nx=MathMax(0,MathMin(g_DragPX0+mx-g_DragMX0,cw-g_PW));
         int ny=MathMax(0,MathMin(g_DragPY0+my-g_DragMY0,ch-g_PH));
         if(nx!=g_PX||ny!=g_PY){ MovePanel(nx-g_PX,ny-g_PY); g_PX=nx; g_PY=ny; }
      } else if(!ld&&g_Dragging){
         int ddx=mx-g_DragMX0, ddy=my-g_DragMY0;
         g_DragHappened=MathSqrt((double)ddx*ddx+(double)ddy*ddy)>5;
         g_Dragging=false; ChartSetInteger(0,CHART_MOUSE_SCROLL,true);
      }
      return;
   }

   if(id==CHARTEVENT_OBJECT_CLICK){
      if(StringFind(sparam,PFX+"B_")==0||StringFind(sparam,PFX+"T_")==0){
         ObjectSetInteger(0,sparam,OBJPROP_STATE,false);
         HandleClick(sparam); return;
      }
      if(g_DragHappened) g_DragHappened=false;
   }
}

void HandleClick(string n)
{
   if(n==PFX+"B_LOT")    { if(g_LotEditing) CommitLotEdit(); else StartLotEdit(); return; }
   if(n==PFX+"B_MINI")   { ToggleMinimize(); return; }
   if(n==PFX+"B_MAXM")   { ToggleMaximize(); return; }
   if(n==PFX+"B_INFO")   { g_InfoVisible=!g_InfoVisible; if(g_InfoVisible) g_SettingsVisible=false; BuildPanel(); UpdateAllUI(); return; }
   if(n==PFX+"B_SETTINGS"){ g_SettingsVisible=!g_SettingsVisible; if(g_SettingsVisible) g_InfoVisible=false; BuildPanel(); UpdateAllUI(); return; }
   if(n==PFX+"B_CLOSE")  { ExpertRemove(); return; }
   if(n==PFX+"B_TH1")    { g_Theme=THEME_MIDNIGHT; ApplyTheme(); BuildPanel(); UpdateAllUI(); return; }
   if(n==PFX+"B_TH2")    { g_Theme=THEME_GRAPHITE; ApplyTheme(); BuildPanel(); UpdateAllUI(); return; }
   if(n==PFX+"B_TH3")    { g_Theme=THEME_EMERALD;  ApplyTheme(); BuildPanel(); UpdateAllUI(); return; }
   if(g_Minimized) return;
   if(g_LotEditing) CancelLotEdit();
   if(n==PFX+"T_BUY")  { ExecuteBuy(); return; }
   if(n==PFX+"T_SELL") { ExecuteSell(); return; }
   if(n==PFX+"B_MINUS"){ AdjustLot(-1); return; }
   if(n==PFX+"B_PLUS") { AdjustLot(1); return; }
   if(n==PFX+"B_LINES"){ g_ShowLines=!g_ShowLines; ObjTxt(PFX+"B_LINES",g_ShowLines?"LINES ON":"LINES OFF"); return; }
   if(n==PFX+"B_HIDETP"){ g_HideSLTP=!g_HideSLTP; ObjTxt(PFX+"B_HIDETP",g_HideSLTP?"SL/TP HID":"SL/TP"); return; }
   if(n==PFX+"B_CAL")  { CloseAll(); SetStat("ALL CLOSED",gC_WARN); return; }
   if(n==PFX+"B_CPR")  { CloseProfit(); SetStat("PROFIT CLOSED",gC_POS); return; }
   if(n==PFX+"B_CLO")  { CloseLoss(); SetStat("LOSS CLOSED",gC_WARN); return; }
   if(n==PFX+"B_CP5")  { PartialClose(50); SetStat("50% PARTIAL",gC_ACCENT); return; }
   if(n==PFX+"B_BE")   { ForceBE(); return; }
   if(n==PFX+"B_TRON") { g_UseTrailing=true;  UIToggles(); return; }
   if(n==PFX+"B_TROFF"){ g_UseTrailing=false; UIToggles(); return; }
   if(n==PFX+"B_TMON") { g_UseTimeMgr=true;  UIToggles(); return; }
   if(n==PFX+"B_TMOFF"){ g_UseTimeMgr=false; UIToggles(); return; }
   if(n==PFX+"B_EQON") { g_UseEquityProt=true;  UIToggles(); return; }
   if(n==PFX+"B_EQOFF"){ g_UseEquityProt=false; UIToggles(); return; }
   if(n==PFX+"B_EQR")  { g_EquityLocked=false; ResetDailyAnchor(true); SetStat("PROTECTION RESET",gC_POS); return; }
}

//====================================================================
// OBJECT PRIMITIVES
//====================================================================
bool ObjExists(string n){ return ObjectFind(0,n)>=0; }
void ObjTxt(string n,string t){ if(ObjExists(n)) ObjectSetString(0,n,OBJPROP_TEXT,t); }
void ObjClr(string n,color c) { if(ObjExists(n)) ObjectSetInteger(0,n,OBJPROP_COLOR,c); }
void ObjBG(string n,color c)  { if(ObjExists(n)) ObjectSetInteger(0,n,OBJPROP_BGCOLOR,c); }

void Rect(string n,int x,int y,int w,int h,color bg,color brd)
{
   ObjectCreate(0,n,OBJ_RECTANGLE_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);  ObjectSetInteger(0,n,OBJPROP_BORDER_COLOR,brd);
   ObjectSetInteger(0,n,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,false);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,10);
}
void Lbl(string n,string t,int x,int y,color c,int sz=8,string font="Segoe UI")
{
   ObjectCreate(0,n,OBJ_LABEL,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetString(0,n,OBJPROP_TEXT,t);       ObjectSetString(0,n,OBJPROP_FONT,font);
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,FontSize(sz)); ObjectSetInteger(0,n,OBJPROP_COLOR,c);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,false);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,20);
}
void Btn(string n,string t,int x,int y,int w,int h,color bg,color fg=clrWhite)
{
   ObjectCreate(0,n,OBJ_BUTTON,0,0,0);
   ObjectSetInteger(0,n,OBJPROP_CORNER,CORNER_LEFT_UPPER);
   ObjectSetInteger(0,n,OBJPROP_XDISTANCE,x); ObjectSetInteger(0,n,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,n,OBJPROP_XSIZE,w);     ObjectSetInteger(0,n,OBJPROP_YSIZE,h);
   ObjectSetString(0,n,OBJPROP_TEXT,t);       ObjectSetString(0,n,OBJPROP_FONT,"Segoe UI Semibold");
   ObjectSetInteger(0,n,OBJPROP_FONTSIZE,ButtonFontSize(t,7,w));  ObjectSetInteger(0,n,OBJPROP_BGCOLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_COLOR,fg);    ObjectSetInteger(0,n,OBJPROP_BORDER_COLOR,bg);
   ObjectSetInteger(0,n,OBJPROP_SELECTABLE,false);
   ObjectSetInteger(0,n,OBJPROP_HIDDEN,false);
   ObjectSetInteger(0,n,OBJPROP_BACK,false);
   ObjectSetInteger(0,n,OBJPROP_ZORDER,1000);
   ObjectSetInteger(0,n,OBJPROP_STATE,false);
}
//+------------------------------------------------------------------+
//| END — TradingPanel Pro v2.81 by jpXCode                          |
//+------------------------------------------------------------------+
