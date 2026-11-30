import Foundation

/// Page for Weg ① (YouTube IFrame Player API). Separate from WebPlayerView so the macOS test can use it.
enum WebPlayerPage {
    static func html(id: String, start: Int, origin: String) -> String {
        return """
        <!DOCTYPE html><html><head><meta charset="utf-8">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
        <style>html,body{margin:0;padding:0;background:#000;width:100%;height:100%;overflow:hidden}
        #p{position:absolute;top:0;left:0;width:100%;height:100%}</style></head>
        <body><div id="p"></div><script>
        var player=null,ready=false;
        function send(o){try{window.webkit.messageHandlers.yt.postMessage(o)}catch(e){}}
        window.onerror=function(m){send({e:'js',m:String(m)})};
        function onYouTubeIframeAPIReady(){
          player=new YT.Player('p',{width:'100%',height:'100%',videoId:'\(id)',
            playerVars:{playsinline:1,autoplay:1,mute:1,hl:'de',start:\(start),rel:0,modestbranding:1,fs:1,iv_load_policy:3,
                        origin:'\(origin)',widget_referrer:'\(origin)'},
            events:{
              onReady:function(e){ready=true;send({e:'ready',d:player.getDuration()});e.target.playVideo()},
              onStateChange:function(e){send({e:'state',s:e.data})},
              onError:function(e){send({e:'error',code:e.data})}
            }});
          setInterval(function(){
            if(ready&&player&&player.getCurrentTime){
              send({e:'time',t:player.getCurrentTime()||0,d:player.getDuration()||0,s:player.getPlayerState()})
            }
          },1000);
        }
        var tag=document.createElement('script');
        tag.src='https://www.youtube.com/iframe_api';
        tag.onerror=function(){send({e:'error',code:-1})};
        document.head.appendChild(tag);
        </script></body></html>
        """
    }
}
