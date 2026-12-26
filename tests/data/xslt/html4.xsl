<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the html method with version 4.0: HTML 4 (no DOCTYPE unless one is
     asked for), indented; the elements without an end tag are those of
     HTML 4 (not source, track, wbr and keygen) -->
<xsl:output method="html" version="4.0" encoding="iso-8859-1"/>
<xsl:template match="/">
<html lang="de"><head><title>Rechnung &amp; &#220;bersicht</title><meta http-equiv="content-type" content="x"/><meta name="a" content="b"/><link rel="stylesheet" href="&#252;.css"/><style type="text/css">td &gt; b { content: "&#8364;" }</style><script type="text/javascript">if (a &lt; b &amp;&amp; c) { x("&#252;"); }</script></head>
<body bgcolor="#fff"><h1>&#220;ber&#160;uns</h1><p>Text <b>fett</b> und <i>kursiv</i>, 5 &lt; 6 &gt; 4 &#8364;<br/>neu &#169;</p><hr noshade="noshade"/><p/>
<ul><li>eins</li><li>zwei <a href="x y.html?a=1&amp;b=&#252;">l</a></li></ul>
<table border="1"><tr><td nowrap="nowrap">1</td><th/><td><img src="a.gif" alt="a&lt;b&gt;&quot;&#10;c&#8364;" ismap="ismap"/></td></tr></table>
<form action="&#228;"><input type="checkbox" checked="checked" disabled="disabled"/><select multiple="multiple"><option selected="selected">1</option></select><textarea rows="1">
 a
  b</textarea></form><pre>
 x
   y</pre><p>a<wbr/>b</p><video><source src="a"/><track src="b"/></video></body></html>
</xsl:template>
</xsl:stylesheet>
