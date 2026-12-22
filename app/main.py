import os
import psycopg
from fastapi import FastAPI, Response
app = FastAPI()
color = os.environ['COLOR']
@app.get('/')
def root():
    return {'color': color, 'version': os.environ['VERSION']}
@app.get('/health')
def health():
    return {'status': 'ok'}
@app.get('/data')
def data():
    with psycopg.connect('host=db-'+color+' dbname=postgres user=postgres password=labpass') as conn:
        return {'rows': conn.execute('select id, name from items order by id').fetchall()}
@app.get('/metrics')
def metrics():
    return Response('lab_error_ratio '+os.getenv('ERROR_RATIO','0')+'\n', media_type='text/plain')
