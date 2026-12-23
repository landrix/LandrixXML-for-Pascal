<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate when dynamic evaluation is disabled (the line
     noevaluate of the .params file; XSLT 3.0 10.4): its xsl:fallback
     children run, without one it is the dynamic error XTDE3175; an
     instruction that is not evaluated is no error. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
  <t n="fallback"><xsl:evaluate xpath="'1 + 1'"><xsl:fallback>fallback</xsl:fallback></xsl:evaluate></t>
  <t n="two-fallbacks"><xsl:evaluate xpath="'1 + 1'"><xsl:with-param name="a" select="1"/><xsl:fallback>one </xsl:fallback><xsl:fallback>two</xsl:fallback></xsl:evaluate></t>
  <t n="no-fallback"><xsl:try><xsl:evaluate xpath="'1 + 1'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="operands-not-evaluated"><xsl:try><xsl:evaluate xpath="error(xs:QName('err:MINE'))"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="not-reached"><xsl:if test="/nothing"><xsl:evaluate xpath="'1 + 1'"/></xsl:if>ok</t>
</out>
</xsl:template>
</xsl:stylesheet>
