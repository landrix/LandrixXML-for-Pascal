<?xml version="1.0" encoding="UTF-8"?>
<!-- snapshot#0 and snapshot#1 (XSLT 3.0 18.4): the node copied with its
     ancestors (their names, namespaces and attributes), a new tree per
     node and per call; a node without a parent copied as copy-of() does
     it -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:p="urn:p" xmlns:a="urn:a" exclude-result-prefixes="p a">
  <xsl:template match="/">
    <out>
      <xsl:variable name="b" select="/doc/p:e/b"/>
      <xsl:variable name="s" select="snapshot($b)"/>
      <b1 name="{name($s)}" same="{$s is $b}" rootdoc="{$s/root() instance of document-node()}" path="{path($s)}"
          anc="{$s/ancestor::* ! name()}" sib="{count($s/../*)}" parentattrs="{$s/../@* ! name()}"
          docattrs="{$s/../../@* ! name()}" deq="{deep-equal($s, $b)}" ns="{sort(in-scope-prefixes($s))}"
          pns="{sort(in-scope-prefixes($s/..))}" base="{base-uri($s)}" n="{count($s/root()//node())}"
          docuri="{exists(document-uri($s/root()))}"/>
      <xsl:variable name="a" select="snapshot(/doc/p:e/@a:x)"/>
      <a1 kind="{$a instance of attribute()}" name="{name($a)}" parent="{name($a/..)}" pa="{$a/../@* ! name()}"
          children="{count($a/../node())}" up="{$a/../.. ! name()}" root="{$a/root() instance of document-node()}"/>
      <xsl:variable name="t" select="snapshot(/doc/p:e/b/text())"/>
      <t1 v="{$t}" parent="{name($t/..)}" pc="{count($t/../node())}" path="{path($t)}"/>
      <xsl:variable name="c" select="snapshot(/doc/p:e/b/comment())"/>
      <c1 v="{$c}" path="{path($c)}" pc="{count($c/../node())}"/>
      <xsl:variable name="d" select="snapshot(/)"/>
      <d1 doc="{$d instance of document-node()}" same="{$d is /}" n="{count($d//node())}"
          docuri="{exists(document-uri($d))}"/>
      <xsl:variable name="pl" as="element()"><r2 q="1"><s x="1"><u/></s></r2></xsl:variable>
      <pl1 v="{snapshot($pl/s/u)/ancestor::* ! name()}" root="{snapshot($pl/s/u)/root() ! name()}"
          top="{name(snapshot($pl))}" topn="{count(snapshot($pl)//node())}"/>
      <xsl:variable name="m" select="snapshot(($b, 1, 'x'))"/>
      <m1 n="{count($m)}" v="{$m[2] + 1}, {$m[3]}"/>
      <z1><xsl:for-each select="$b/node()"><x v="{snapshot() ! path(.)}"/></xsl:for-each></z1>
      <seq diff="{let $s := snapshot(($b, $b)) return $s[1] is $s[2]}" n="{count(snapshot(($b, $b)))}"
          order="{snapshot(($b/comment(), $b/text())) ! string()}"
          rootsame="{let $s := snapshot(($b, $b/text())) return $s[1]/root() is $s[2]/root()}"/>
      <fb v="{snapshot#1($b) ! name()}" f0="{$b ! snapshot#0() ! name()}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
