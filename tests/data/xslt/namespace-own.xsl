<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- namespace nodes without a parent: in variables, functions and
       parameters, copied, with snapshot() -->
  <xsl:output indent="yes"/>
  <xsl:function name="f:n" as="namespace-node()">
    <xsl:param name="p" as="xs:string"/>
    <xsl:namespace name="{$p}" select="concat('urn:', $p)"/>
  </xsl:function>
  <xsl:function name="f:new" new-each-time="yes"><xsl:namespace name="p" select="'urn:p'"/></xsl:function>
  <xsl:template match="/">
    <xsl:variable name="v" as="node()*">
      <xsl:namespace name="p" select="'urn:p'"/>
      <xsl:namespace name="" select="'urn:q'"/>
      <xsl:namespace name="xml" select="'http://www.w3.org/XML/1998/namespace'"/>
    </xsl:variable>
    <xsl:variable name="mixed" as="node()*">
      <xsl:namespace name="p" select="'urn:p'"/><e/><xsl:namespace name="q" select="'urn:q'"/><g/>
    </xsl:variable>
    <xsl:variable name="copy-of" as="node()*"><xsl:copy-of select="/*/namespace::*"/></xsl:variable>
    <xsl:variable name="sequence" as="node()*"><xsl:sequence select="/*/namespace::*"/></xsl:variable>
    <xsl:variable name="copy" as="node()*"><xsl:for-each select="/*/namespace::*"><xsl:copy/></xsl:for-each></xsl:variable>
    <xsl:variable name="string" as="xs:string"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable>
    <xsl:variable name="snapshot" select="snapshot(/*/*[1]/namespace::*)"/>
    <out>
      <xsl:for-each select="$v">
        <v name="{name()}" local="{local-name()}" uri="{namespace-uri()}" string="{string()}" parents="{count(..)}"
          root="{root() is .}" path="{path()}" same="{. is $v[1]}" base="{empty(base-uri())}" node-name="{node-name()}"
          children="{has-children()}" ancestors="{count(ancestor-or-self::node())}" axis="{count(namespace::*)}"/>
      </xsl:for-each>
      <ids><xsl:value-of select="count(distinct-values($v/generate-id()))"/></ids>
      <types><xsl:value-of select="$v ! (. instance of namespace-node()), $v instance of attribute()+"/></types>
      <equal><xsl:value-of select="deep-equal($v[1], /*/namespace::p), deep-equal($v, $v)"/></equal>
      <order><xsl:for-each select="$mixed/."><xsl:value-of select="name()"/></xsl:for-each></order>
      <copies><xsl:value-of select="$copy-of/name(), '|', $sequence/name(), '|', $copy/name(), count($copy-of/..),
        count($sequence/..), count($copy/..), count($copy-of | $sequence | $copy)"/></copies>
      <copy-of-function><xsl:value-of select="copy-of(/*/namespace::*) ! (name(), count(..), string())"/></copy-of-function>
      <axes><xsl:for-each select="$v[1], /*/namespace::p, snapshot($v[1])">
        <xsl:value-of select="count(self::node()), count(descendant-or-self::node()), count(descendant-or-self::namespace-node()), count(.//self::node()),
          count(ancestor-or-self::node()), count(following::node()), count(preceding::node()), ''"/>
      </xsl:for-each></axes>
      <string><xsl:value-of select="$string"/></string>
      <function><xsl:sequence select="f:n('z')"/><xsl:copy-of select="f:n('y')"/><xsl:value-of select="f:n('x') is f:n('x')"/></function>
      <xsl:variable name="calls" as="namespace-node()*">
        <xsl:for-each select="//*"><xsl:sequence select="f:new()"/></xsl:for-each>
      </xsl:variable>
      <new-each-time><xsl:value-of select="$calls[1] is $calls[2], count($calls | ())"/></new-each-time>
      <parameter>
        <xsl:call-template name="t">
          <xsl:with-param name="n" as="namespace-node()"><xsl:namespace name="z" select="'urn:z'"/></xsl:with-param>
        </xsl:call-template>
      </parameter>
      <snapshot><xsl:value-of select="$snapshot/name(), '|', count($snapshot), count($snapshot/..), $snapshot/string(), '|',
        $snapshot/../name(), '|', $snapshot/../../name(), '|', $snapshot ! path(.), '|',
        $snapshot[1]/root() instance of document-node(), count($snapshot[1]/root()//node()), count($snapshot/../@*)"/></snapshot>
      <snapshot-own><xsl:value-of select="snapshot($v[1]) ! (name(), . is $v[1], count(..), string())"/></snapshot-own>
    </out>
  </xsl:template>
  <xsl:template name="t">
    <xsl:param name="n" as="namespace-node()"/>
    <xsl:param name="m" as="namespace-node()?"><xsl:namespace name="m" select="'urn:m'"/></xsl:param>
    <xsl:sequence select="$n, $m"/>
  </xsl:template>
</xsl:stylesheet>
