<!-- the types of the declarations in xsl:override are compared as types,
     not as written: white space, the default element namespace, the default of use -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:f="urn:f" xmlns:g="urn:g" xmlns:s="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<xsl:use-package name="urn:override-types">
  <xsl:override>
    <xsl:function name="f:map" as="s:string"><xsl:param name="m" as="map(s:string,item()*)"/><xsl:sequence select="'override'"/></xsl:function>
    <xsl:function name="f:element"><xsl:param name="e" as="element(g:d)"/><xsl:sequence select="'override'"/></xsl:function>
    <xsl:template name="a"><xsl:context-item as="item()" use="optional"/>a</xsl:template>
    <xsl:template name="b"><xsl:context-item as="item()"/>b</xsl:template>
  </xsl:override>
</xsl:use-package>
<xsl:variable name="e" as="element()"><g:d/></xsl:variable>
<xsl:template match="/"><o map="{f:map(map{})}" element="{f:element($e)}"><xsl:call-template name="a"/><xsl:call-template name="b"/></o></xsl:template>
</xsl:stylesheet>
