<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: a target expression with an undeclared variable is
     the dynamic error XTDE3160 (XSLT 3.0 10.4), also when the same
     instruction evaluated the same string before with that variable. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template name="run">
  <xsl:param name="params" as="map(*)"/>
  <xsl:try><xsl:evaluate xpath="'$a + 1'" with-params="$params"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try>
</xsl:template>
<xsl:template match="/">
<out>
  <t n="first"><xsl:try><xsl:evaluate xpath="'$a + 1'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="with"><xsl:call-template name="run"><xsl:with-param name="params" select="map{QName('', 'a'): 1}"/></xsl:call-template></t>
  <t n="without"><xsl:call-template name="run"><xsl:with-param name="params" select="map{QName('', 'b'): 1}"/></xsl:call-template></t>
  <t n="with-again"><xsl:call-template name="run"><xsl:with-param name="params" select="map{QName('', 'a'): 2}"/></xsl:call-template></t>
</out>
</xsl:template>
</xsl:stylesheet>
