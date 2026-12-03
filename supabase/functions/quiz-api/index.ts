import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const cors={ 'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS' };
const json=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async(req)=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 if(req.method!=='POST')return json({error:'Use POST'},405);
 const url=Deno.env.get('SUPABASE_URL'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 if(!url||!key)return json({error:'Game service is not configured'},500);
 const db=createClient(url,key,{auth:{persistSession:false}});
 try{
  const body=await req.json();
  if(body.action==='start'){
   if(typeof body.name!=='string'||typeof body.phone!=='string')return json({error:'Name and phone are required'},400);
   const {data,error}=await db.rpc('start_quiz',{p_name:body.name,p_phone:body.phone});
   if(error)throw error;
   return json(data);
  }
  if(body.action==='answer'){
   if(typeof body.ticket!=='string'||typeof body.questionNumber!=='number'||(body.choice!==null&&(!Number.isInteger(body.choice)||body.choice<0||body.choice>3)))return json({error:'Invalid answer request'},400);
   if(typeof body.questionId!=='string')return json({error:'Invalid question'},400);
   const {data,error}=await db.rpc('submit_quiz_answer',{p_ticket:body.ticket,p_position:body.questionNumber,p_question_id:body.questionId,p_selected:body.choice});
   if(error)throw error;
   return json(data);
  }
  return json({error:'Unknown action'},400);
 }catch(err){
  const message=err instanceof Error?err.message:'Request failed';
  return json({error:message},400);
 }
});
