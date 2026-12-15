<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:j="http://www.w3.org/2005/xpath-functions">
<!-- xml-to-json on elements a stylesheet builds (a temporary tree, a
     result element in a variable), on a subtree, with indent -->
<xsl:output method="text"/>
<xsl:variable name="v">
  <j:map>
    <j:array key="a"><j:number>1e6</j:number><j:boolean> 0 </j:boolean><j:null/><j:string>a/b"c</j:string></j:array>
    <j:string key="t" escaped="true">\u00e9\n</j:string>
    <j:map key="m"/>
  </j:map>
</xsl:variable>
<xsl:variable name="e" as="element()">
  <j:array><j:string>e</j:string></j:array>
</xsl:variable>
<xsl:template match="/">
<xsl:value-of select="xml-to-json($v)"/>|<xsl:value-of
  select="xml-to-json($e), xml-to-json($v/j:map/j:array/j:string)"/>|<xsl:value-of
  select="xml-to-json($v, map{'indent':true()})"/>|<xsl:value-of
  select="function-available('xml-to-json', 1)"/>
</xsl:template>
</xsl:stylesheet>
