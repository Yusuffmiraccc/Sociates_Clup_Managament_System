(() => {
  const token = document.querySelector('meta[name="csrf-token"]').content;
  const club = () => document.getElementById('club-id').value;
  const msg = text => { document.getElementById('memory-message').textContent = text; };
  async function api(path, options = {}) {
    options.headers = {...(options.headers || {}), 'X-CSRF-Token': token};
    const res = await fetch(`/api/memory${path}`, options);
    const data = await res.json();
    if (!res.ok) throw new Error(data.error || 'İşlem başarısız.');
    return data;
  }
  async function load() {
    try {
      const records = {};
      for (const kind of ['documents','decisions','tasks','handovers']) {
        const {items} = await api(`/${kind}?clubId=${encodeURIComponent(club())}`);
        records[kind]=items;
        const list = document.getElementById(kind); list.replaceChildren();
        for (const item of items) {
          const li = document.createElement('li'); li.textContent = `${item.Title} — ${item.Status || item.DecisionDate || item.OriginalFileName || ''}`;
          if(kind==='decisions' && item.Detail){const p=document.createElement('p');p.textContent=item.Detail;li.append(p);}
          if(kind==='tasks' && item.Description){const p=document.createElement('p');p.textContent=item.Description;li.append(p);}
          if (kind === 'documents') { const a=document.createElement('a'); a.href=`/api/memory/documents/${item.DocumentID}/download`; a.textContent=' indir'; a.onclick=async e=>{e.preventDefault();try{const r=await fetch(a.href);if(!r.ok)throw new Error('İndirme reddedildi.');const blob=await r.blob();const u=URL.createObjectURL(blob);const x=document.createElement('a');x.href=u;x.download=item.OriginalFileName;x.click();URL.revokeObjectURL(u);}catch(err){msg(err.message);}}; li.append(a); }
          if (kind === 'tasks' && ['Open','InProgress'].includes(item.Status)) { const b=document.createElement('button'); b.textContent=item.Status==='Open'?'Başlat':'Tamamla'; b.onclick=async()=>{try{await api(`/tasks/${item.TaskID}`,{method:'PATCH',headers:{'Content-Type':'application/json'},body:JSON.stringify({status:item.Status==='Open'?'InProgress':'Completed'})});await load();}catch(err){msg(err.message);}};li.append(b); }
          if (kind === 'handovers') {
            const detailButton=document.createElement('button');detailButton.textContent='Devir ayrıntıları';detailButton.onclick=async()=>{try{const x=await api(`/handovers/${item.HandoverID}`);const details=document.createElement('p');details.textContent=`Belgeler: ${x.documents.map(y=>y.Title).join(', ')||'—'}; Kararlar: ${x.decisions.map(y=>y.Title).join(', ')||'—'}; Görevler: ${x.tasks.map(y=>y.Title+' ('+y.Status+')').join(', ')||'—'}`;li.append(details);}catch(err){msg(err.message);}};li.append(detailButton);
            const action=async name=>{try{await api(`/handovers/${item.HandoverID}/actions`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({action:name,handoverDate:new Date().toISOString().slice(0,10)})});await load();msg('Devir işlemi kaydedildi.');}catch(err){msg(err.message);}};
            const add=(label,fn)=>{const b=document.createElement('button');b.textContent=label;b.onclick=fn;li.append(b);};
            if(item.Status==='Draft') add('Başlat',()=>action('start'));
            if(item.Status==='InProgress') {
              add('Benim onayım',()=>action('confirm'));
              add('Tamamla',()=>action('complete'));
              for (const [kind, items, idField] of [['Document',records.documents,'DocumentID'],['Decision',records.decisions,'DecisionID'],['Task',records.tasks,'TaskID']]) {
                const select=document.createElement('select'); const empty=document.createElement('option');empty.value='';empty.textContent=`Bağla: ${kind}`;select.append(empty);
                for(const entry of items){const opt=document.createElement('option');opt.value=entry[idField];opt.textContent=entry.Title || entry.OriginalFileName;select.append(opt);}
                const b=document.createElement('button');b.textContent='Kayda bağla';b.onclick=async()=>{if(!select.value)return;try{await api(`/handovers/${item.HandoverID}/links`,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({kind,recordId:Number(select.value)})});msg('Kayıt devre bağlandı.');}catch(err){msg(err.message);}};li.append(select,b);
              }
            }
          }
          list.append(li);
        }
      }
      msg('Kulüp kayıtları yüklendi.');
    } catch (e) { msg(e.message); }
  }
  document.getElementById('load-memory').onclick=load;
  document.getElementById('document-form').onsubmit=async e=>{e.preventDefault();const fd=new FormData(e.currentTarget);fd.set('clubId',club());try{await api('/documents',{method:'POST',body:fd});e.currentTarget.reset();await load();msg('Belge yüklendi.');}catch(err){msg(err.message);}};
  for (const [form,endpoint] of [['decision-form','/decisions'],['task-form','/tasks'],['handover-form','/handovers']]) document.getElementById(form).onsubmit=async e=>{e.preventDefault();const body=Object.fromEntries(new FormData(e.currentTarget));body.clubId=Number(club());for(const k of Object.keys(body))if(body[k]==='')body[k]=null;try{await api(endpoint,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});e.currentTarget.reset();await load();msg('Kayıt oluşturuldu.');}catch(err){msg(err.message);}};
})();
