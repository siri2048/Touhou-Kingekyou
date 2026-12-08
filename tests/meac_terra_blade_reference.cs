// Standalone float32 reference for the supplied MEAC source. No Terraria/FNA
// assembly is loaded. The explicit row-vector matrices follow Helper.Vec3RotBy.
using System;

public static class MeacTerraBladeReference
{
    static float[] Mul(float[] v, float[] m) => new float[] {
        v[0]*m[0]+v[1]*m[3]+v[2]*m[6],
        v[0]*m[1]+v[1]*m[4]+v[2]*m[7],
        v[0]*m[2]+v[1]*m[5]+v[2]*m[8] };

    static float[] Ellipse(float radius, float rotation, float tilt)
    {
        float c=(float)Math.Cos(-rotation), s=(float)Math.Sin(-rotation);
        float[] v=Mul(new float[]{radius,0,0},new float[]{c,-s,0,s,c,0,0,0,1});
        c=(float)Math.Cos(tilt); s=(float)Math.Sin(tilt);
        v=Mul(v,new float[]{1,0,0,0,c,-s,0,s,c});
        float k=-500f/(v[2]-500f);
        return new float[]{k*v[0],k*v[1]};
    }

    public static float[][] Trace()
    {
        float x=0,y=0,rotation=0;
        float[][] result=new float[42][];
        for(int timer=0;timer<42;timer++)
        {
            float len=(float)Math.Sqrt(x*x+y*y);
            float cx=len==0?0:x/len*6f, cy=len==0?0.006f:y/len*6f;
            if(timer<20)
            {
                float[] target=Ellipse(110f,-(float)Math.PI/2f-0.5f,-0.8f);
                x=x+(target[0]-x)*0.08f; y=y+(target[1]-y)*0.08f;
                float centerLength=(float)Math.Sqrt(cx*cx+cy*cy);
                x+=cx/centerLength*3f; y+=cy/centerLength*3f;
                rotation=(float)Math.Atan2(y,x);
            }
            else if(timer>20 && timer<35)
            {
                rotation+=0.35f;
                float[] v=Ellipse(120f,rotation,-0.8f); x=v[0]; y=v[1];
            }
            result[timer]=new float[]{timer,x,y,cx,cy,rotation,timer<20?0:Math.Min(30,timer-19)};
        }
        return result;
    }
}
