<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: fn:function-lookup in the target expression also finds
     the functions the expression cannot call by name (the functions of
     XSLT, a private stylesheet function); XSLT 3.0 10.4.2 allows
     functions that are available dynamically only. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:function name="f:private" visibility="private"><xsl:param name="x"/><xsl:sequence select="$x * 2"/></xsl:function>
<xsl:function name="f:public" visibility="public"><xsl:param name="x"/><xsl:sequence select="$x * 3"/></xsl:function>
<xsl:variable name="fn" select="'http://www.w3.org/2005/xpath-functions'"/>
<xsl:variable name="names" as="xs:string*" select="
  'current#0', 'current-merge-group#0', 'current-merge-group#1',
  'current-merge-key#0', 'current-output-uri#0', 'regex-group#1', 'key#2', 'key#3', 'document#1', 'document#2',
  'system-property#1', 'available-system-properties#0', 'function-available#1', 'function-available#2',
  'element-available#1', 'type-available#1', 'unparsed-entity-uri#1', 'unparsed-entity-public-id#1',
  'accumulator-before#1', 'accumulator-after#1', 'stream-available#1', 'generate-id#1', 'format-number#2',
  'copy-of#1', 'snapshot#1', 'doc#1', 'static-base-uri#0', 'count#1', 'nosuch#1'"/>
<xsl:template match="/">
<out>
  <xsl:for-each select="$names">
    <t name="{.}"><xsl:evaluate xpath="'exists(function-lookup(QName($uri, $local), $arity))'">
      <xsl:with-param name="uri" select="$fn"/>
      <xsl:with-param name="local" select="substring-before(., '#')"/>
      <xsl:with-param name="arity" select="xs:integer(substring-after(., '#'))"/>
    </xsl:evaluate></t>
  </xsl:for-each>
  <t n="current-group"><xsl:try><xsl:evaluate xpath="'exists(function-lookup(QName($uri, ''current-group''), 0))'"><xsl:with-param name="uri" select="$fn"/></xsl:evaluate><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="current-grouping-key"><xsl:try><xsl:evaluate xpath="'exists(function-lookup(QName($uri, ''current-grouping-key''), 0))'"><xsl:with-param name="uri" select="$fn"/></xsl:evaluate><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="private"><xsl:evaluate xpath="'exists(function-lookup(QName(''urn:f'', ''private''), 1))'"/></t>
  <t n="private-called"><xsl:evaluate xpath="'function-lookup(QName(''urn:f'', ''private''), 1)(4)'"/></t>
  <t n="public-called"><xsl:evaluate xpath="'function-lookup(QName(''urn:f'', ''public''), 1)(4)'"/></t>
  <t n="system-property-called"><xsl:evaluate xpath="'function-lookup(QName($uri, ''system-property''), 1)(''xsl:vendor'') ne '''''"><xsl:with-param name="uri" select="$fn"/></xsl:evaluate></t>
  <t n="reference-private"><xsl:try><xsl:evaluate xpath="'f:private#1'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  <t n="reference-current"><xsl:try><xsl:evaluate xpath="'current#0'"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
</out>
</xsl:template>
</xsl:stylesheet>
