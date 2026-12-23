<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: a with-params value that is not a single map is the
     type error XTTE3165 (XSLT 3.0 10.4). -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:function name="f:any" as="item()*"><xsl:param name="x" as="item()*"/><xsl:sequence select="$x"/></xsl:function>
<xsl:template match="/">
<out>
  <t n="map"><xsl:evaluate xpath="'$a + $b'" with-params="map{xs:QName('a'): 1, QName('', 'b'): 2}"/></t>
  <t n="string-keys"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any(map{'a': 1})"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="integer"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any(1)"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="empty"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any(())"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="two-maps"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any((map{}, map{}))"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="array"><xsl:try><xsl:evaluate xpath="'1'" with-params="f:any([1])"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
</out>
</xsl:template>
</xsl:stylesheet>
