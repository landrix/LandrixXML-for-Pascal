<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:p="urn:p" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all" expand-text="yes">
<!-- xsl:evaluate: the namespaces of the target expression (XSLT 3.0
     10.4.1): those of the instruction, or the in-scope namespaces of
     the node namespace-context selects. -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:function name="f:any" as="item()*"><xsl:param name="x" as="item()*"/><xsl:sequence select="$x"/></xsl:function>
<xsl:function name="f:twice" visibility="public"><xsl:param name="x"/><xsl:sequence select="$x * 2"/></xsl:function>
<xsl:variable name="calls" as="xs:string*" select="
  'count(p:a)', 'count(q:a)', 'count(a)', 'count(b)', 'count(*:a)', 'count(Q{urn:p}a)', 'count(Q{urn:d}b)',
  'xs:integer(''1'')', 'Q{http://www.w3.org/2001/XMLSchema}integer(''1'')', '''1'' cast as xs:integer',
  'f:twice(2)', 'Q{urn:f}twice(2)', 'fn:count(1)', 'count(1)', 'math:pi() gt 3', 'map:size(map{})',
  'xml:space', 'count(@xml:id)', 'string(QName(''urn:p'', ''q:x''))', 'in-scope-prefixes(.)[. = ''q'']',
  'element(a)', 'count(self::root)', '$q:v', '$p:v', '$v', '. instance of element(root)',
  '. instance of element(q:root)', 'resolve-QName(''q:a'', .)'"/>
<xsl:variable name="top" select="/*"/>
<xsl:template name="run">
  <xsl:param name="ns" as="node()?"/>
  <xsl:param name="focus" as="item()" select="/*"/>
  <xsl:for-each select="$calls">
    <t call="{.}"><xsl:try>
      <xsl:choose>
        <xsl:when test="exists($ns)"><xsl:evaluate xpath="." context-item="$focus" namespace-context="$ns"><xsl:with-param name="p:v" select="'pv'"/><xsl:with-param name="v" select="'v'"/></xsl:evaluate></xsl:when>
        <xsl:otherwise><xsl:evaluate xpath="." context-item="$focus"><xsl:with-param name="p:v" select="'pv'"/><xsl:with-param name="v" select="'v'"/></xsl:evaluate></xsl:otherwise>
      </xsl:choose>
      <xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  </xsl:for-each>
</xsl:template>
<xsl:template match="/">
<out>
  <instruction><xsl:call-template name="run"/></instruction>
  <instruction-default xpath-default-namespace="urn:d"><xsl:for-each select="'count(b)', 'count(a)', '. instance of element(root)'"><t call="{.}"><xsl:evaluate xpath="." context-item="$top" xpath-default-namespace="urn:d"/></t></xsl:for-each></instruction-default>
  <element><xsl:call-template name="run"><xsl:with-param name="ns" select="/*/*:n"/></xsl:call-template></element>
  <attribute><xsl:call-template name="run"><xsl:with-param name="ns" select="/*/*:n/@at"/></xsl:call-template></attribute>
  <text><xsl:call-template name="run"><xsl:with-param name="ns" select="/*/*:n/text()"/></xsl:call-template></text>
  <no-default><xsl:call-template name="run"><xsl:with-param name="ns" select="/*/*:m"/></xsl:call-template></no-default>
  <document><xsl:call-template name="run"><xsl:with-param name="ns" select="/"/></xsl:call-template></document>
  <errors>
    <xsl:variable name="root" select="/*"/>
    <xsl:for-each select="1 to 5">
      <xsl:variable name="i" select="."/>
      <t n="{.}"><xsl:try><xsl:evaluate xpath="'1'" namespace-context="f:any(((), 1, 'a', ($root, $root/*[1]), map{})[$i])"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
    </xsl:for-each>
    <t n="empty"><xsl:try><xsl:evaluate xpath="'1'" namespace-context="f:any(())"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
    <t n="two"><xsl:try><xsl:evaluate xpath="'1'" namespace-context="f:any(($root, $root/*[1]))"/><xsl:catch>!{local-name-from-QName($err:code)}</xsl:catch></xsl:try></t>
  </errors>
</out>
</xsl:template>
</xsl:stylesheet>
